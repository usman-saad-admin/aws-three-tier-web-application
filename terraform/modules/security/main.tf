# ==============================================================================
# Data Sources: Account, Partition & Optional CloudFront Managed Prefix List
# ==============================================================================
data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

data "aws_ec2_managed_prefix_list" "cloudfront" {
  count = var.restrict_alb_to_cloudfront ? 1 : 0
  name  = "com.amazonaws.global.cloudfront.origin-facing"
}

locals {
  account_id  = data.aws_caller_identity.current.account_id
  partition   = data.aws_partition.current.partition
  region      = data.aws_region.current.name
  name_prefix = "${var.project_name}-${var.environment}"

  # AWS VPC DNS Resolver always resides at base VPC network address + 2 (e.g., 10.0.0.2/32)
  vpc_dns_resolver_cidr = "${cidrhost(var.vpc_cidr, 2)}/32"

  # Determine whether optional least-privilege inline EC2 policies are needed
  has_custom_app_permissions = (
    length(var.app_secrets_arns) > 0 ||
    length(var.app_s3_artifact_arns) > 0 ||
    length(var.app_log_group_arns) > 0 ||
    var.enable_kms_cmk
  )

  common_tags = merge(
    {
      Project     = var.project_name
      Environment = var.environment
      Owner       = var.owner
      Component   = "security"
      ManagedBy   = "terraform"
    },
    var.tags
  )
}

# ==============================================================================
# 1. ALB Security Group (Public Entry Point — Terminates Internet/CloudFront)
# ==============================================================================
resource "aws_security_group" "alb" {
  name_prefix = "${local.name_prefix}-sg-alb-"
  description = "Least-privilege security group for the internet-facing Application Load Balancer"
  vpc_id      = var.vpc_id

  revoke_rules_on_delete = true

  lifecycle {
    create_before_destroy = true

    precondition {
      condition     = var.enable_alb_http_ingress || var.enable_alb_https_ingress
      error_message = "At least one of enable_alb_http_ingress or enable_alb_https_ingress must be true."
    }

    precondition {
      condition     = !(var.restrict_alb_to_cloudfront && var.enable_alb_http_ingress && var.enable_alb_https_ingress)
      error_message = "AWS com.amazonaws.global.cloudfront.origin-facing consumes 55 of the default 60 inbound rules per Security Group. Enable only one origin port (HTTP 80 without ACM, or HTTPS 443 with ACM) when restrict_alb_to_cloudfront is true, or request an AWS SG rule quota increase first."
    }
  }

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-sg-alb"
    Tier = "public"
  })
}

# ALB Inbound HTTP (from configurable CIDRs when not restricted to CloudFront prefix list)
resource "aws_vpc_security_group_ingress_rule" "alb_http_cidr" {
  for_each = var.enable_alb_http_ingress && !var.restrict_alb_to_cloudfront ? toset(var.alb_ingress_cidrs) : toset([])

  security_group_id = aws_security_group.alb.id
  description       = "Allow inbound HTTP to ALB from approved CIDR ${each.value}"
  ip_protocol       = "tcp"
  from_port         = var.alb_http_port
  to_port           = var.alb_http_port
  cidr_ipv4         = each.value

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-alb-in-http"
  })
}

# ALB Inbound HTTP (strictly from CloudFront origin-facing prefix list)
resource "aws_vpc_security_group_ingress_rule" "alb_http_cloudfront" {
  count = var.enable_alb_http_ingress && var.restrict_alb_to_cloudfront ? 1 : 0

  security_group_id = aws_security_group.alb.id
  description       = "Allow inbound HTTP to ALB strictly from AWS CloudFront origin-facing PoPs"
  ip_protocol       = "tcp"
  from_port         = var.alb_http_port
  to_port           = var.alb_http_port
  prefix_list_id    = data.aws_ec2_managed_prefix_list.cloudfront[0].id

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-alb-in-http-cf"
  })
}

# ALB Inbound HTTPS (from configurable CIDRs when not restricted to CloudFront prefix list)
resource "aws_vpc_security_group_ingress_rule" "alb_https_cidr" {
  for_each = var.enable_alb_https_ingress && !var.restrict_alb_to_cloudfront ? toset(var.alb_ingress_cidrs) : toset([])

  security_group_id = aws_security_group.alb.id
  description       = "Allow inbound HTTPS to ALB from approved CIDR ${each.value}"
  ip_protocol       = "tcp"
  from_port         = var.alb_https_port
  to_port           = var.alb_https_port
  cidr_ipv4         = each.value

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-alb-in-https"
  })
}

# ALB Inbound HTTPS (strictly from CloudFront origin-facing prefix list)
resource "aws_vpc_security_group_ingress_rule" "alb_https_cloudfront" {
  count = var.enable_alb_https_ingress && var.restrict_alb_to_cloudfront ? 1 : 0

  security_group_id = aws_security_group.alb.id
  description       = "Allow inbound HTTPS to ALB strictly from AWS CloudFront origin-facing PoPs"
  ip_protocol       = "tcp"
  from_port         = var.alb_https_port
  to_port           = var.alb_https_port
  prefix_list_id    = data.aws_ec2_managed_prefix_list.cloudfront[0].id

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-alb-in-https-cf"
  })
}

# ALB Outbound -> Strictly to Application Tier Security Group on app_port
resource "aws_vpc_security_group_egress_rule" "alb_to_app" {
  security_group_id            = aws_security_group.alb.id
  description                  = "Allow ALB to forward requests and health checks strictly to Application SG on port ${var.app_port}"
  ip_protocol                  = "tcp"
  from_port                    = var.app_port
  to_port                      = var.app_port
  referenced_security_group_id = aws_security_group.app.id

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-alb-out-app"
  })
}

# ==============================================================================
# 2. Application Tier Security Group (Private EC2 — Zero Public/SSH Ingress)
# ==============================================================================
resource "aws_security_group" "app" {
  name_prefix = "${local.name_prefix}-sg-app-"
  description = "Least-privilege security group for private EC2 application instances (no public or SSH ingress)"
  vpc_id      = var.vpc_id

  revoke_rules_on_delete = true

  lifecycle {
    create_before_destroy = true

    precondition {
      condition     = var.enable_alb_http_ingress || var.enable_alb_https_ingress
      error_message = "At least one of enable_alb_http_ingress or enable_alb_https_ingress must be true."
    }

    precondition {
      condition     = !(var.restrict_alb_to_cloudfront && var.enable_alb_http_ingress && var.enable_alb_https_ingress)
      error_message = "AWS com.amazonaws.global.cloudfront.origin-facing consumes 55 of the default 60 inbound rules per Security Group. Enable only one origin port (HTTP 80 without ACM, or HTTPS 443 with ACM) when restrict_alb_to_cloudfront is true, or request an AWS SG rule quota increase first."
    }
  }

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-sg-app"
    Tier = "private-app"
  })
}

# App Inbound <- Strictly from ALB Security Group on app_port (NO 0.0.0.0/0, NO SSH 22)
resource "aws_vpc_security_group_ingress_rule" "app_from_alb" {
  security_group_id            = aws_security_group.app.id
  description                  = "Allow application traffic strictly from ALB security group on port ${var.app_port}"
  ip_protocol                  = "tcp"
  from_port                    = var.app_port
  to_port                      = var.app_port
  referenced_security_group_id = aws_security_group.alb.id

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-app-in-alb"
  })
}

# App Outbound -> Strictly to Database Security Group on PostgreSQL port
resource "aws_vpc_security_group_egress_rule" "app_to_db" {
  security_group_id            = aws_security_group.app.id
  description                  = "Allow PostgreSQL connectivity strictly to Database security group on port ${var.db_port}"
  ip_protocol                  = "tcp"
  from_port                    = var.db_port
  to_port                      = var.db_port
  referenced_security_group_id = aws_security_group.db.id

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-app-out-db"
  })
}

# App Outbound -> HTTPS (443) for SSM Session Manager, Secrets Manager, CloudWatch, S3 & Docker pulls
resource "aws_vpc_security_group_egress_rule" "app_https_egress" {
  security_group_id = aws_security_group.app.id
  description       = "Allow outbound HTTPS (443) for SSM Session Manager, AWS APIs (Secrets Manager, CloudWatch, S3), and Docker/OS updates"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = "0.0.0.0/0"

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-app-out-https"
  })
}

# App Outbound -> VPC DNS Resolver ONLY (UDP 53) so internal/AWS/RDS hostnames resolve under strict egress
resource "aws_vpc_security_group_egress_rule" "app_dns_udp" {
  security_group_id = aws_security_group.app.id
  description       = "Allow outbound UDP DNS strictly to the VPC DNS resolver (${local.vpc_dns_resolver_cidr})"
  ip_protocol       = "udp"
  from_port         = 53
  to_port           = 53
  cidr_ipv4         = local.vpc_dns_resolver_cidr

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-app-out-dns-udp"
  })
}

# App Outbound -> VPC DNS Resolver ONLY (TCP 53 for large DNS responses / DNSSEC)
resource "aws_vpc_security_group_egress_rule" "app_dns_tcp" {
  security_group_id = aws_security_group.app.id
  description       = "Allow outbound TCP DNS strictly to the VPC DNS resolver (${local.vpc_dns_resolver_cidr})"
  ip_protocol       = "tcp"
  from_port         = 53
  to_port           = 53
  cidr_ipv4         = local.vpc_dns_resolver_cidr

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-app-out-dns-tcp"
  })
}

# ==============================================================================
# 3. Database Tier Security Group (Isolated RDS PostgreSQL — Zero Egress Needed)
# ==============================================================================
resource "aws_security_group" "db" {
  name_prefix = "${local.name_prefix}-sg-db-"
  description = "Least-privilege security group for isolated Amazon RDS PostgreSQL (app tier ingress only)"
  vpc_id      = var.vpc_id

  revoke_rules_on_delete = true

  lifecycle {
    create_before_destroy = true

    precondition {
      condition     = var.enable_alb_http_ingress || var.enable_alb_https_ingress
      error_message = "At least one of enable_alb_http_ingress or enable_alb_https_ingress must be true."
    }

    precondition {
      condition     = !(var.restrict_alb_to_cloudfront && var.enable_alb_http_ingress && var.enable_alb_https_ingress)
      error_message = "AWS com.amazonaws.global.cloudfront.origin-facing consumes 55 of the default 60 inbound rules per Security Group. Enable only one origin port (HTTP 80 without ACM, or HTTPS 443 with ACM) when restrict_alb_to_cloudfront is true, or request an AWS SG rule quota increase first."
    }
  }

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-sg-db"
    Tier = "private-db"
  })
}

# DB Inbound <- Strictly from Application Tier Security Group on PostgreSQL port 5432
resource "aws_vpc_security_group_ingress_rule" "db_from_app" {
  security_group_id            = aws_security_group.db.id
  description                  = "Allow PostgreSQL access strictly from Application security group on port ${var.db_port}"
  ip_protocol                  = "tcp"
  from_port                    = var.db_port
  to_port                      = var.db_port
  referenced_security_group_id = aws_security_group.app.id

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-db-in-app"
  })
}

# Note: No outbound rules are defined on aws_security_group.db.
# AWS Security Groups are stateful, so response packets to sg-app are permitted automatically
# while preventing the database tier from initiating any outbound network connections.

# ==============================================================================
# 4. Optional Application KMS Customer Managed Key (Cost-Controlled)
# ==============================================================================
data "aws_iam_policy_document" "app_kms_key_policy" {
  count = var.enable_kms_cmk ? 1 : 0

  statement {
    sid    = "EnableRootAccountAdministration"
    effect = "Allow"

    principals {
      type        = "AWS"
      identifiers = ["arn:${local.partition}:iam::${local.account_id}:root"]
    }

    actions   = ["kms:*"]
    resources = ["*"]
  }

  # Required by AWS CloudWatch Logs to encrypt Log Groups with a customer-managed KMS key
  statement {
    sid    = "AllowCloudWatchLogsEncryption"
    effect = "Allow"

    principals {
      type        = "Service"
      identifiers = ["logs.${local.region}.amazonaws.com"]
    }

    actions = [
      "kms:Encrypt*",
      "kms:Decrypt*",
      "kms:ReEncrypt*",
      "kms:GenerateDataKey*",
      "kms:Describe*",
    ]
    resources = ["*"]

    condition {
      test     = "ArnLike"
      variable = "kms:EncryptionContext:aws:logs:arn"
      values   = ["arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:*"]
    }
  }

  # Allow CloudWatch Alarms to publish encrypted alerts to KMS-encrypted SNS topics
  statement {
    sid    = "AllowCloudWatchAlarmsToUseKeyForSNS"
    effect = "Allow"

    principals {
      type        = "Service"
      identifiers = ["cloudwatch.amazonaws.com"]
    }

    actions = [
      "kms:Decrypt",
      "kms:GenerateDataKey*",
    ]
    resources = ["*"]

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account_id]
    }
  }
}

resource "aws_kms_key" "app" {
  count = var.enable_kms_cmk ? 1 : 0

  description             = "KMS CMK for ${local.name_prefix} application data, secrets, and storage encryption"
  deletion_window_in_days = var.kms_deletion_window_in_days
  enable_key_rotation     = true
  policy                  = data.aws_iam_policy_document.app_kms_key_policy[0].json

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-app-kms"
  })
}

resource "aws_kms_alias" "app" {
  count = var.enable_kms_cmk ? 1 : 0

  name          = "alias/${local.name_prefix}-app"
  target_key_id = aws_kms_key.app[0].key_id
}

# ==============================================================================
# 5. Least-Privilege EC2 IAM Role & Instance Profile (SSM Session Manager — No SSH)
# ==============================================================================
data "aws_iam_policy_document" "ec2_assume_role" {
  count = var.enable_app_ssm_role ? 1 : 0

  statement {
    sid     = "AllowEC2AssumeRole"
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "app_ec2" {
  count = var.enable_app_ssm_role ? 1 : 0

  name               = "${local.name_prefix}-app-ec2-role"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume_role[0].json

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-app-ec2-role"
  })
}

# Core AWS managed policy enabling keyless SSM Session Manager access (replaces SSH/Bastion)
resource "aws_iam_role_policy_attachment" "app_ec2_ssm" {
  count = var.enable_app_ssm_role ? 1 : 0

  role       = aws_iam_role.app_ec2[0].name
  policy_arn = "arn:${local.partition}:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

# Optional scoped runtime permissions (wired cleanly as Secrets, S3, and CloudWatch modules are added)
data "aws_iam_policy_document" "app_ec2_least_privilege" {
  count = var.enable_app_ssm_role && local.has_custom_app_permissions ? 1 : 0

  dynamic "statement" {
    for_each = length(var.app_secrets_arns) > 0 ? [1] : []

    content {
      sid    = "AllowReadSpecificRDSCredentials"
      effect = "Allow"
      actions = [
        "secretsmanager:GetSecretValue",
        "secretsmanager:DescribeSecret",
      ]
      resources = var.app_secrets_arns
    }
  }

  dynamic "statement" {
    for_each = length(var.app_s3_artifact_arns) > 0 ? [1] : []

    content {
      sid       = "AllowReadAppArtifactsFromS3"
      effect    = "Allow"
      actions   = ["s3:GetObject"]
      resources = var.app_s3_artifact_arns
    }
  }

  dynamic "statement" {
    for_each = length(var.app_log_group_arns) > 0 ? [1] : []

    content {
      sid    = "AllowWriteAppCloudWatchLogs"
      effect = "Allow"
      actions = [
        "logs:CreateLogStream",
        "logs:PutLogEvents",
        "logs:DescribeLogStreams",
      ]
      resources = flatten([
        for arn in var.app_log_group_arns : [arn, "${arn}:*"]
      ])
    }
  }

  dynamic "statement" {
    for_each = var.enable_kms_cmk ? [1] : []

    content {
      sid       = "AllowDecryptWithAppKMSKey"
      effect    = "Allow"
      actions   = ["kms:Decrypt"]
      resources = [aws_kms_key.app[0].arn]
    }
  }
}

resource "aws_iam_role_policy" "app_ec2_least_privilege" {
  count = var.enable_app_ssm_role && local.has_custom_app_permissions ? 1 : 0

  name   = "${local.name_prefix}-app-ec2-least-privilege"
  role   = aws_iam_role.app_ec2[0].id
  policy = data.aws_iam_policy_document.app_ec2_least_privilege[0].json
}

resource "aws_iam_instance_profile" "app_ec2" {
  count = var.enable_app_ssm_role ? 1 : 0

  name = "${local.name_prefix}-app-ec2-profile"
  role = aws_iam_role.app_ec2[0].name

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-app-ec2-profile"
  })
}
