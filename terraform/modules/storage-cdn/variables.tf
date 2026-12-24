variable "project_name" {
  description = "Short project identifier used for consistent naming and tagging."
  type        = string
}

variable "environment" {
  description = "Deployment environment name (dev, staging, prod)."
  type        = string

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be one of: dev, staging, prod."
  }
}

variable "owner" {
  description = "Owner or team name recorded in resource tags."
  type        = string
}

variable "alb_dns_name" {
  description = "DNS hostname of the Application Load Balancer serving /api/* requests."
  type        = string
}

variable "alb_origin_protocol_policy" {
  description = "Protocol CloudFront uses to connect to the ALB origin: 'http-only' (dev without ACM) or 'https-only' (prod with ACM)."
  type        = string
  default     = "http-only"

  validation {
    condition     = contains(["http-only", "https-only"], var.alb_origin_protocol_policy)
    error_message = "alb_origin_protocol_policy must be 'http-only' or 'https-only'."
  }
}

variable "origin_verify_header_name" {
  description = "Custom HTTP header name injected on CloudFront -> ALB requests."
  type        = string
  default     = "X-Origin-Verify"
}

variable "origin_verify_header_value" {
  description = "High-entropy shared secret injected into CloudFront -> ALB requests to block direct ALB bypass."
  type        = string
  default     = null
  sensitive   = true
}

variable "cloudfront_price_class" {
  description = "CloudFront edge price class (PriceClass_100 = North America & Europe, lowest cost)."
  type        = string
  default     = "PriceClass_100"

  validation {
    condition     = contains(["PriceClass_100", "PriceClass_200", "PriceClass_All"], var.cloudfront_price_class)
    error_message = "cloudfront_price_class must be PriceClass_100, PriceClass_200, or PriceClass_All."
  }
}

variable "cloudfront_acm_certificate_arn" {
  description = "Optional ACM certificate ARN in us-east-1 for custom CloudFront domain aliases (null uses default *.cloudfront.net TLS cert)."
  type        = string
  default     = null
}

variable "custom_domain_aliases" {
  description = "Optional list of custom CNAMEs for the CloudFront distribution (requires cloudfront_acm_certificate_arn)."
  type        = list(string)
  default     = []
}

variable "kms_key_arn" {
  description = "Optional KMS CMK ARN for encrypting the private backend artifacts S3 bucket (null uses SSE-S3 AES256)."
  type        = string
  default     = null
}

variable "force_destroy" {
  description = "Allow Terraform to destroy non-empty S3 buckets (true in dev for clean lab teardown; false in prod)."
  type        = bool
  default     = true
}

variable "tags" {
  description = "Additional tags merged onto all storage and CDN resources."
  type        = map(string)
  default     = {}
}
