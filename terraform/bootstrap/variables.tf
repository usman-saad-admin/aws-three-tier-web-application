variable "project_name" {
  description = "Short project identifier used for consistent resource naming and tagging."
  type        = string
  default     = "cloudtrack"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,14}[a-z0-9]$", var.project_name))
    error_message = "project_name must be 3-16 lowercase alphanumeric characters or hyphens, starting with a letter and ending with an alphanumeric character."
  }
}

variable "aws_region" {
  description = "AWS region where the Terraform remote state bucket will be provisioned."
  type        = string
  default     = "us-east-1"

  validation {
    condition     = can(regex("^[a-z]{2}-[a-z]+-[0-9]$", var.aws_region))
    error_message = "aws_region must be a valid AWS region identifier (e.g., us-east-1)."
  }
}

variable "owner" {
  description = "Owner or team name recorded in resource tags."
  type        = string
  default     = "cloud-engineering"

  validation {
    condition     = length(trimspace(var.owner)) >= 2 && length(var.owner) <= 64
    error_message = "owner must be between 2 and 64 characters."
  }
}

variable "state_bucket_prefix" {
  description = "Prefix for the globally unique Terraform state S3 bucket name (account ID and region are appended automatically)."
  type        = string
  default     = "tfstate"

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{1,12}[a-z0-9]$", var.state_bucket_prefix))
    error_message = "state_bucket_prefix must be 3-14 lowercase alphanumeric characters or hyphens so the full S3 bucket name never exceeds 63 characters."
  }
}

variable "enable_kms_cmk" {
  description = "If true, creates a dedicated AWS KMS Customer Managed Key (~$1.00/month) for state encryption. If false, uses SSE-S3 AES256 ($0/month fixed key cost)."
  type        = bool
  default     = false
}

variable "kms_deletion_window_in_days" {
  description = "Waiting period in days before a scheduled KMS CMK deletion is completed (7-30 days)."
  type        = number
  default     = 7

  validation {
    condition     = var.kms_deletion_window_in_days >= 7 && var.kms_deletion_window_in_days <= 30
    error_message = "kms_deletion_window_in_days must be between 7 and 30."
  }
}

variable "noncurrent_version_expiration_days" {
  description = "Number of days to retain noncurrent Terraform state object versions before automatic expiration."
  type        = number
  default     = 90

  validation {
    condition     = var.noncurrent_version_expiration_days >= 7 && var.noncurrent_version_expiration_days <= 365
    error_message = "noncurrent_version_expiration_days must be between 7 and 365."
  }
}

variable "force_destroy" {
  description = "Allow Terraform to destroy the state bucket even if it contains objects. Keep false to prevent accidental loss of state history."
  type        = bool
  default     = false
}

variable "enable_github_oidc" {
  description = "Provision an AWS IAM OIDC Provider and least-privilege Plan/Deploy roles for keyless GitHub Actions CI/CD."
  type        = bool
  default     = false
}

variable "github_repository" {
  description = "GitHub repository in 'owner/repo' format allowed to assume OIDC roles (required when enable_github_oidc is true)."
  type        = string
  default     = null

  validation {
    condition     = var.github_repository == null || can(regex("^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$", var.github_repository))
    error_message = "github_repository must be in 'owner/repository' format (e.g., myuser/aws-three-tier-web-application)."
  }
}

variable "additional_tags" {
  description = "Optional extra tags merged onto all bootstrap resources."
  type        = map(string)
  default     = {}
}
