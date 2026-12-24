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

variable "alb_arn_suffix" {
  description = "ALB ARN suffix for CloudWatch ALB metric dimensions."
  type        = string
}

variable "target_group_arn_suffix" {
  description = "ALB Target Group ARN suffix for CloudWatch target health dimensions."
  type        = string
}

variable "asg_name" {
  description = "Auto Scaling Group name for EC2 CPU alarm dimensions."
  type        = string
}

variable "db_instance_id" {
  description = "RDS PostgreSQL instance identifier for database metric alarms."
  type        = string
}

variable "alert_email" {
  description = "Optional email address subscribed to the CloudWatch SNS alarm topic (null skips email subscription)."
  type        = string
  default     = null

  validation {
    condition     = var.alert_email == null || can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", var.alert_email))
    error_message = "alert_email must be null or a valid email address."
  }
}

variable "enable_cloudtrail" {
  description = "Enable AWS CloudTrail management event trail writing to an encrypted audit S3 bucket (first management trail has $0 CloudTrail fee)."
  type        = bool
  default     = true
}

variable "cloudtrail_log_retention_days" {
  description = "Lifecycle expiration in days for CloudTrail audit logs in S3."
  type        = number
  default     = 90

  validation {
    condition     = var.cloudtrail_log_retention_days >= 7 && var.cloudtrail_log_retention_days <= 3650
    error_message = "cloudtrail_log_retention_days must be between 7 and 3650 days."
  }
}

variable "kms_key_arn" {
  description = "Optional KMS CMK ARN for SNS topic and CloudTrail S3 encryption (null uses AWS-managed encryption)."
  type        = string
  default     = null
}

variable "force_destroy_audit_bucket" {
  description = "Allow Terraform to destroy non-empty CloudTrail audit bucket (true in dev for clean lab teardown; false in prod)."
  type        = bool
  default     = true
}

variable "tags" {
  description = "Additional tags merged onto all monitoring and governance resources."
  type        = map(string)
  default     = {}
}
