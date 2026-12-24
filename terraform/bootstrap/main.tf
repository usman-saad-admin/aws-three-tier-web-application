# ==============================================================================
# Data Sources: Current AWS Account & Partition Context
# ==============================================================================
data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

# ==============================================================================
# Optional KMS Customer Managed Key (CMK) for State Encryption
# Default: disabled (uses free SSE-S3 AES256); enable for strict CMK compliance.
# ==============================================================================
data "aws_iam_policy_document" "kms_key_policy" {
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
}

resource "aws_kms_key" "terraform_state" {
  count = var.enable_kms_cmk ? 1 : 0

  description             = "KMS CMK for encrypting ${var.project_name} Terraform remote state in S3"
  deletion_window_in_days = var.kms_deletion_window_in_days
  enable_key_rotation     = true
  policy                  = data.aws_iam_policy_document.kms_key_policy[0].json

  tags = {
    Name = "${local.name_prefix}-state-kms"
  }
}

resource "aws_kms_alias" "terraform_state" {
  count = var.enable_kms_cmk ? 1 : 0

  name          = "alias/${var.project_name}-terraform-state"
  target_key_id = aws_kms_key.terraform_state[0].key_id
}

# ==============================================================================
# Amazon S3 Bucket: Terraform Remote State + Native S3 Lockfile (.tflock)
# ==============================================================================
resource "aws_s3_bucket" "terraform_state" {
  bucket        = local.state_bucket_name
  force_destroy = var.force_destroy

  tags = {
    Name    = local.state_bucket_name
    Purpose = "Terraform remote state storage and native S3 state locking"
  }
}

# Disable legacy S3 ACLs so bucket owner enforces uniform IAM/policy access
resource "aws_s3_bucket_ownership_controls" "terraform_state" {
  bucket = aws_s3_bucket.terraform_state.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

# Block 100% of public access pathways
resource "aws_s3_bucket_public_access_block" "terraform_state" {
  bucket = aws_s3_bucket.terraform_state.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# Enable versioning for state rollback and accidental overwrite recovery
resource "aws_s3_bucket_versioning" "terraform_state" {
  bucket = aws_s3_bucket.terraform_state.id

  versioning_configuration {
    status = "Enabled"
  }
}

# Encrypt every object at rest (SSE-S3 AES256 by default, or optional KMS CMK)
resource "aws_s3_bucket_server_side_encryption_configuration" "terraform_state" {
  bucket = aws_s3_bucket.terraform_state.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = local.sse_algorithm
      kms_master_key_id = var.enable_kms_cmk ? aws_kms_key.terraform_state[0].arn : null
    }
    bucket_key_enabled = var.enable_kms_cmk
  }
}

# Lifecycle controls: clean up stale multipart uploads and aged noncurrent versions
resource "aws_s3_bucket_lifecycle_configuration" "terraform_state" {
  bucket = aws_s3_bucket.terraform_state.id

  depends_on = [aws_s3_bucket_versioning.terraform_state]

  rule {
    id     = "cleanup-noncurrent-versions-and-incomplete-uploads"
    status = "Enabled"

    filter {}

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }

    # Remove orphaned delete markers created by frequent .tflock lock/unlock cycles
    expiration {
      expired_object_delete_marker = true
    }

    noncurrent_version_expiration {
      noncurrent_days           = var.noncurrent_version_expiration_days
      newer_noncurrent_versions = 10
    }
  }
}

# ==============================================================================
# Hardened Bucket Policy: Enforce TLS 1.2+ in Transit & Prevent SSE Downgrade
# ==============================================================================
data "aws_iam_policy_document" "state_bucket_policy" {
  # Reject any unencrypted HTTP request
  statement {
    sid    = "DenyInsecureTransport"
    effect = "Deny"

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    actions = ["s3:*"]
    resources = [
      aws_s3_bucket.terraform_state.arn,
      "${aws_s3_bucket.terraform_state.arn}/*",
    ]

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }

  # Reject outdated TLS versions below 1.2
  statement {
    sid    = "DenyOutdatedTLS"
    effect = "Deny"

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    actions = ["s3:*"]
    resources = [
      aws_s3_bucket.terraform_state.arn,
      "${aws_s3_bucket.terraform_state.arn}/*",
    ]

    condition {
      test     = "NumericLessThan"
      variable = "s3:TlsVersion"
      values   = ["1.2"]
    }
  }

  # Prevent SSE downgrade if a caller explicitly specifies an encryption header.
  # Uses StringNotEqualsIfExists so conditional .tflock writes that rely on
  # S3 bucket default encryption are not rejected while wrong headers are blocked.
  statement {
    sid    = "DenyIncorrectEncryptionHeader"
    effect = "Deny"

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    actions   = ["s3:PutObject"]
    resources = ["${aws_s3_bucket.terraform_state.arn}/*"]

    condition {
      test     = "StringNotEqualsIfExists"
      variable = "s3:x-amz-server-side-encryption"
      values   = [local.sse_algorithm]
    }
  }

  # When CMK mode is enabled, reject PutObject calls specifying a different KMS key
  dynamic "statement" {
    for_each = var.enable_kms_cmk ? [1] : []

    content {
      sid    = "DenyIncorrectKMSKey"
      effect = "Deny"

      principals {
        type        = "*"
        identifiers = ["*"]
      }

      actions   = ["s3:PutObject"]
      resources = ["${aws_s3_bucket.terraform_state.arn}/*"]

      condition {
        test     = "StringNotEqualsIfExists"
        variable = "s3:x-amz-server-side-encryption-aws-kms-key-id"
        values   = [aws_kms_key.terraform_state[0].arn]
      }
    }
  }
}

resource "aws_s3_bucket_policy" "terraform_state" {
  bucket = aws_s3_bucket.terraform_state.id
  policy = data.aws_iam_policy_document.state_bucket_policy.json

  depends_on = [aws_s3_bucket_public_access_block.terraform_state]
}

# ==============================================================================
# Least-Privilege IAM Policy for Terraform State & Native S3 Lockfile Access
# Attach this policy to engineers or GitHub Actions OIDC roles in Phase 5/6.
# ==============================================================================
data "aws_iam_policy_document" "terraform_state_access" {
  statement {
    sid       = "AllowListStateBucket"
    effect    = "Allow"
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.terraform_state.arn]
  }

  # s3:DeleteObject is required by Terraform >= 1.10 native S3 lockfile
  # (use_lockfile = true) to release *.tflock lock files after plan/apply.
  statement {
    sid    = "AllowReadWriteAndLockStateObjects"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:PutObject",
      "s3:DeleteObject",
    ]
    resources = [
      "${aws_s3_bucket.terraform_state.arn}/env/*",
    ]
  }

  dynamic "statement" {
    for_each = var.enable_kms_cmk ? [1] : []

    content {
      sid    = "AllowKMSForRemoteState"
      effect = "Allow"
      actions = [
        "kms:Encrypt",
        "kms:Decrypt",
        "kms:ReEncrypt*",
        "kms:GenerateDataKey*",
        "kms:DescribeKey",
      ]
      resources = [aws_kms_key.terraform_state[0].arn]
    }
  }
}

resource "aws_iam_policy" "terraform_state_access" {
  name        = "${local.name_prefix}-state-access-policy"
  description = "Least-privilege IAM policy for ${var.project_name} Terraform S3 remote state and native S3 lockfile operations"
  policy      = data.aws_iam_policy_document.terraform_state_access.json

  tags = {
    Name = "${local.name_prefix}-state-access-policy"
  }
}
