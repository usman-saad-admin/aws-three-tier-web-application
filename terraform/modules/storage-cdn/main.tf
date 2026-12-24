# ==============================================================================
# Data Sources: Account, Region & AWS Managed CloudFront Policies
# ==============================================================================
data "aws_caller_identity" "current" {}

data "aws_region" "current" {}

data "aws_cloudfront_cache_policy" "caching_optimized" {
  name = "Managed-CachingOptimized"
}

data "aws_cloudfront_cache_policy" "caching_disabled" {
  name = "Managed-CachingDisabled"
}

data "aws_cloudfront_origin_request_policy" "all_viewer_except_host" {
  name = "Managed-AllViewerExceptHostHeader"
}

data "aws_cloudfront_response_headers_policy" "security_headers" {
  name = "Managed-SecurityHeadersPolicy"
}

locals {
  account_id  = data.aws_caller_identity.current.account_id
  region      = data.aws_region.current.name
  name_prefix = "${var.project_name}-${var.environment}"

  static_bucket_name    = "${local.name_prefix}-static-${local.account_id}-${local.region}"
  artifacts_bucket_name = "${local.name_prefix}-artifacts-${local.account_id}-${local.region}"

  s3_origin_id  = "s3-static-frontend"
  alb_origin_id = "alb-api-backend"

  common_tags = merge(
    {
      Project     = var.project_name
      Environment = var.environment
      Owner       = var.owner
      Component   = "storage-cdn"
      ManagedBy   = "terraform"
    },
    var.tags
  )
}

# ==============================================================================
# 1. Private Amazon S3 Bucket: Static Frontend Assets (Served ONLY via OAC)
# ==============================================================================
resource "aws_s3_bucket" "static_assets" {
  bucket        = local.static_bucket_name
  force_destroy = var.force_destroy

  tags = merge(local.common_tags, {
    Name    = local.static_bucket_name
    Purpose = "Private static frontend assets delivered via CloudFront OAC"
  })
}

resource "aws_s3_bucket_ownership_controls" "static_assets" {
  bucket = aws_s3_bucket.static_assets.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_public_access_block" "static_assets" {
  bucket = aws_s3_bucket.static_assets.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "static_assets" {
  bucket = aws_s3_bucket.static_assets.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "static_assets" {
  bucket = aws_s3_bucket.static_assets.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "static_assets" {
  bucket     = aws_s3_bucket.static_assets.id
  depends_on = [aws_s3_bucket_versioning.static_assets]

  rule {
    id     = "expire-old-static-versions"
    status = "Enabled"

    filter {}

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }

    noncurrent_version_expiration {
      noncurrent_days = 30
    }
  }
}

# ==============================================================================
# 2. Private Amazon S3 Bucket: Backend Deployment Artifacts (Never Exposed to CDN)
# Separating backend tarballs from the CloudFront static bucket guarantees
# backend source bundles can NEVER be downloaded via the public CDN URL.
# ==============================================================================
resource "aws_s3_bucket" "app_artifacts" {
  bucket        = local.artifacts_bucket_name
  force_destroy = var.force_destroy

  tags = merge(local.common_tags, {
    Name    = local.artifacts_bucket_name
    Purpose = "Private backend deployment bundles accessed only by EC2 IAM role"
  })
}

resource "aws_s3_bucket_ownership_controls" "app_artifacts" {
  bucket = aws_s3_bucket.app_artifacts.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_public_access_block" "app_artifacts" {
  bucket = aws_s3_bucket.app_artifacts.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "app_artifacts" {
  bucket = aws_s3_bucket.app_artifacts.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "app_artifacts" {
  bucket = aws_s3_bucket.app_artifacts.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = var.kms_key_arn != null ? "aws:kms" : "AES256"
      kms_master_key_id = var.kms_key_arn
    }
    bucket_key_enabled = var.kms_key_arn != null
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "app_artifacts" {
  bucket     = aws_s3_bucket.app_artifacts.id
  depends_on = [aws_s3_bucket_versioning.app_artifacts]

  rule {
    id     = "expire-old-artifact-versions"
    status = "Enabled"

    filter {}

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }

    noncurrent_version_expiration {
      noncurrent_days = 30
    }
  }
}

data "aws_iam_policy_document" "app_artifacts_policy" {
  statement {
    sid    = "DenyInsecureTransport"
    effect = "Deny"

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    actions = ["s3:*"]
    resources = [
      aws_s3_bucket.app_artifacts.arn,
      "${aws_s3_bucket.app_artifacts.arn}/*",
    ]

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

resource "aws_s3_bucket_policy" "app_artifacts" {
  bucket     = aws_s3_bucket.app_artifacts.id
  policy     = data.aws_iam_policy_document.app_artifacts_policy.json
  depends_on = [aws_s3_bucket_public_access_block.app_artifacts]
}

# ==============================================================================
# 3. CloudFront Origin Access Control (OAC) & Multi-Origin Distribution
# - Default (/*)  -> Private S3 Static Assets Bucket (CachingOptimized + Security Headers)
# - API (/api/*)  -> Application Load Balancer (CachingDisabled + X-Origin-Verify)
# ==============================================================================
resource "aws_cloudfront_origin_access_control" "s3_static" {
  name                              = "${local.name_prefix}-oac-s3"
  description                       = "Origin Access Control for ${local.name_prefix} private static S3 bucket"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

resource "aws_cloudfront_distribution" "main" {
  enabled             = true
  is_ipv6_enabled     = true
  comment             = "CloudTrack (${var.environment}) multi-origin distribution: S3 static frontend + ALB /api/* backend"
  default_root_object = "index.html"
  price_class         = var.cloudfront_price_class
  aliases             = var.cloudfront_acm_certificate_arn != null ? var.custom_domain_aliases : []

  # Origin 1: Private S3 Static Frontend (via OAC)
  origin {
    domain_name              = aws_s3_bucket.static_assets.bucket_regional_domain_name
    origin_id                = local.s3_origin_id
    origin_access_control_id = aws_cloudfront_origin_access_control.s3_static.id
  }

  # Origin 2: Application Load Balancer Dynamic API Backend
  origin {
    domain_name = var.alb_dns_name
    origin_id   = local.alb_origin_id

    custom_origin_config {
      http_port              = 80
      https_port             = 443
      origin_protocol_policy = var.alb_origin_protocol_policy
      origin_ssl_protocols   = ["TLSv1.2"]
    }

    dynamic "custom_header" {
      for_each = var.origin_verify_header_value != null ? [1] : []

      content {
        name  = var.origin_verify_header_name
        value = var.origin_verify_header_value
      }
    }
  }

  # Default Behavior: Static Frontend Assets (S3 via OAC)
  default_cache_behavior {
    target_origin_id           = local.s3_origin_id
    viewer_protocol_policy     = "redirect-to-https"
    allowed_methods            = ["GET", "HEAD", "OPTIONS"]
    cached_methods             = ["GET", "HEAD"]
    compress                   = true
    cache_policy_id            = data.aws_cloudfront_cache_policy.caching_optimized.id
    response_headers_policy_id = data.aws_cloudfront_response_headers_policy.security_headers.id
  }

  # Dynamic API Behavior: /api/* -> ALB (Never Cached)
  ordered_cache_behavior {
    path_pattern             = "/api/*"
    target_origin_id         = local.alb_origin_id
    viewer_protocol_policy   = "redirect-to-https"
    allowed_methods          = ["DELETE", "GET", "HEAD", "OPTIONS", "PATCH", "POST", "PUT"]
    cached_methods           = ["GET", "HEAD"]
    compress                 = true
    cache_policy_id          = data.aws_cloudfront_cache_policy.caching_disabled.id
    origin_request_policy_id = data.aws_cloudfront_origin_request_policy.all_viewer_except_host.id
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  viewer_certificate {
    cloudfront_default_certificate = var.cloudfront_acm_certificate_arn == null
    acm_certificate_arn            = var.cloudfront_acm_certificate_arn
    ssl_support_method             = var.cloudfront_acm_certificate_arn != null ? "sni-only" : null
    minimum_protocol_version       = var.cloudfront_acm_certificate_arn != null ? "TLSv1.2_2021" : "TLSv1"
  }

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-cloudfront"
  })
}

# ==============================================================================
# 4. Static Bucket Policy: Grant Read ONLY to This CloudFront Distribution + TLS
# ==============================================================================
data "aws_iam_policy_document" "static_assets_policy" {
  statement {
    sid    = "DenyInsecureTransport"
    effect = "Deny"

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    actions = ["s3:*"]
    resources = [
      aws_s3_bucket.static_assets.arn,
      "${aws_s3_bucket.static_assets.arn}/*",
    ]

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }

  statement {
    sid       = "AllowCloudFrontServicePrincipalReadOnly"
    effect    = "Allow"
    actions   = ["s3:GetObject"]
    resources = ["${aws_s3_bucket.static_assets.arn}/*"]

    principals {
      type        = "Service"
      identifiers = ["cloudfront.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "AWS:SourceArn"
      values   = [aws_cloudfront_distribution.main.arn]
    }
  }
}

resource "aws_s3_bucket_policy" "static_assets" {
  bucket     = aws_s3_bucket.static_assets.id
  policy     = data.aws_iam_policy_document.static_assets_policy.json
  depends_on = [aws_s3_bucket_public_access_block.static_assets]
}
