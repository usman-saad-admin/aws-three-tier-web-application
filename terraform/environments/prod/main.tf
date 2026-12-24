locals {
  # Automatically align ALB listener, ALB SG port (staying at 55 <= 60 CloudFront
  # prefix-list rule weight), and CloudFront origin protocol based on ACM cert presence
  use_https_origin = var.alb_acm_certificate_arn != null
}

# ==============================================================================
# High-Entropy Shared Secret for CloudFront -> ALB Origin Verification Header
# ==============================================================================
resource "random_password" "origin_verify" {
  count   = var.enable_origin_verify_header ? 1 : 0
  length  = 40
  special = false
}

# ==============================================================================
# Phase 3.2: Networking Module (High-Availability 3-Tier VPC Across Two AZs)
# ==============================================================================
module "networking" {
  source = "../../modules/networking"

  project_name = var.project_name
  environment  = var.environment
  owner        = var.owner

  vpc_cidr                 = var.vpc_cidr
  availability_zones       = var.availability_zones
  public_subnet_cidrs      = var.public_subnet_cidrs
  private_app_subnet_cidrs = var.private_app_subnet_cidrs
  private_db_subnet_cidrs  = var.private_db_subnet_cidrs

  enable_nat_gateway         = var.enable_nat_gateway
  single_nat_gateway         = var.single_nat_gateway
  enable_s3_gateway_endpoint = var.enable_s3_gateway_endpoint

  enable_flow_logs        = var.enable_flow_logs
  flow_log_traffic_type   = var.flow_log_traffic_type
  flow_log_retention_days = var.flow_log_retention_days

  tags = var.additional_tags
}

# ==============================================================================
# Phase 3.3: Security Module (Tiered Security Groups, SSM Role & Optional CMK)
# ==============================================================================
module "security" {
  source = "../../modules/security"

  project_name = var.project_name
  environment  = var.environment
  owner        = var.owner

  vpc_id   = module.networking.vpc_id
  vpc_cidr = module.networking.vpc_cidr_block

  alb_http_port              = var.alb_http_port
  alb_https_port             = var.alb_https_port
  app_port                   = var.app_port
  db_port                    = var.db_port
  enable_alb_http_ingress    = !local.use_https_origin
  enable_alb_https_ingress   = local.use_https_origin
  restrict_alb_to_cloudfront = var.restrict_alb_to_cloudfront
  alb_ingress_cidrs          = var.alb_ingress_cidrs

  enable_app_ssm_role = true
  enable_kms_cmk      = var.enable_kms_cmk

  tags = var.additional_tags
}

# ==============================================================================
# Phase 3.4: Application Load Balancer Module (Deletion Protection Enabled)
# ==============================================================================
module "alb" {
  source = "../../modules/alb"

  project_name = var.project_name
  environment  = var.environment
  owner        = var.owner

  vpc_id                = module.networking.vpc_id
  public_subnet_ids     = module.networking.public_subnet_ids
  alb_security_group_id = module.security.alb_security_group_id
  app_port              = var.app_port

  acm_certificate_arn        = var.alb_acm_certificate_arn
  enable_http_listener       = !local.use_https_origin
  enable_deletion_protection = true
  enable_access_logs         = false

  enable_origin_verify_header = var.enable_origin_verify_header
  origin_verify_header_value  = var.enable_origin_verify_header ? random_password.origin_verify[0].result : null

  tags = var.additional_tags
}

# ==============================================================================
# Phase 3.6: Amazon RDS PostgreSQL Module (Multi-AZ HA, Encrypted, Secrets Native)
# ==============================================================================
module "rds" {
  source = "../../modules/rds"

  project_name = var.project_name
  environment  = var.environment
  owner        = var.owner

  private_db_subnet_ids = module.networking.private_db_subnet_ids
  db_security_group_id  = module.security.db_security_group_id
  kms_key_arn           = module.security.kms_key_arn

  instance_class              = var.rds_instance_class
  allocated_storage           = var.rds_allocated_storage
  max_allocated_storage       = 200
  db_name                     = var.db_name
  db_username                 = var.db_username
  db_port                     = var.db_port
  multi_az                    = var.rds_multi_az
  backup_retention_period     = 7
  deletion_protection         = var.rds_deletion_protection
  skip_final_snapshot         = false
  enable_performance_insights = true

  tags = var.additional_tags
}

# ==============================================================================
# Phase 3.7: Storage & CDN Module (Private S3 + Multi-Origin CloudFront OAC)
# ==============================================================================
module "storage_cdn" {
  source = "../../modules/storage-cdn"

  project_name = var.project_name
  environment  = var.environment
  owner        = var.owner

  alb_dns_name                   = module.alb.alb_dns_name
  alb_origin_protocol_policy     = local.use_https_origin ? "https-only" : "http-only"
  origin_verify_header_value     = var.enable_origin_verify_header ? random_password.origin_verify[0].result : null
  cloudfront_price_class         = var.cloudfront_price_class
  cloudfront_acm_certificate_arn = var.cloudfront_acm_certificate_arn
  custom_domain_aliases          = var.custom_domain_aliases
  kms_key_arn                    = module.security.kms_key_arn
  force_destroy                  = false

  tags = var.additional_tags
}

# ==============================================================================
# Phase 3.5: Compute & Auto Scaling Module (Multi-AZ Docker AL2023 + IMDSv2)
# ==============================================================================
module "compute" {
  source = "../../modules/compute"

  project_name = var.project_name
  environment  = var.environment
  owner        = var.owner
  aws_region   = var.aws_region

  private_app_subnet_ids    = module.networking.private_app_subnet_ids
  app_security_group_id     = module.security.app_security_group_id
  app_instance_profile_name = module.security.app_instance_profile_name
  target_group_arns         = [module.alb.target_group_arn]
  kms_key_arn               = module.security.kms_key_arn

  instance_type              = var.ec2_instance_type
  root_volume_size_gb        = 20
  min_size                   = var.asg_min_size
  desired_capacity           = var.asg_desired_capacity
  max_size                   = var.asg_max_size
  enable_detailed_monitoring = true
  log_retention_days         = var.app_log_retention_days

  app_port                 = var.app_port
  db_secret_arn            = module.rds.db_master_user_secret_arn
  db_host                  = module.rds.db_address
  db_port                  = module.rds.db_port
  db_name                  = module.rds.db_name
  app_artifact_bucket_name = module.storage_cdn.app_artifacts_bucket_name

  tags = var.additional_tags
}

# ==============================================================================
# Least-Privilege Runtime IAM Policy (Cycle-Free Exact ARN Scoping)
# ==============================================================================
data "aws_iam_policy_document" "app_runtime_least_privilege" {
  statement {
    sid    = "AllowReadRDSMasterSecret"
    effect = "Allow"
    actions = [
      "secretsmanager:GetSecretValue",
      "secretsmanager:DescribeSecret",
    ]
    resources = [module.rds.db_master_user_secret_arn]
  }

  statement {
    sid       = "AllowReadBackendArtifactPrefix"
    effect    = "Allow"
    actions   = ["s3:GetObject"]
    resources = ["${module.storage_cdn.app_artifacts_bucket_arn}/artifacts/*"]
  }

  statement {
    sid    = "AllowPublishAppContainerLogs"
    effect = "Allow"
    actions = [
      "logs:CreateLogStream",
      "logs:PutLogEvents",
      "logs:DescribeLogStreams",
    ]
    resources = [
      module.compute.app_log_group_arn,
      "${module.compute.app_log_group_arn}:*",
    ]
  }
}

resource "aws_iam_role_policy" "app_runtime_least_privilege" {
  name   = "${var.project_name}-${var.environment}-app-runtime-least-privilege"
  role   = module.security.app_iam_role_name
  policy = data.aws_iam_policy_document.app_runtime_least_privilege.json
}

# ==============================================================================
# Phase 3.9: Monitoring, Alarms, SNS & CloudTrail Module
# ==============================================================================
module "monitoring" {
  source = "../../modules/monitoring"

  project_name = var.project_name
  environment  = var.environment
  owner        = var.owner

  alb_arn_suffix          = module.alb.alb_arn_suffix
  target_group_arn_suffix = module.alb.target_group_arn_suffix
  asg_name                = module.compute.asg_name
  db_instance_id          = module.rds.db_instance_id

  alert_email                   = var.alert_email
  enable_cloudtrail             = var.enable_cloudtrail
  cloudtrail_log_retention_days = 365
  kms_key_arn                   = module.security.kms_key_arn
  force_destroy_audit_bucket    = false

  tags = var.additional_tags
}
