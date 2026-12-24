variable "project_name" {
  description = "Short project identifier used for consistent naming and tagging."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,14}[a-z0-9]$", var.project_name))
    error_message = "project_name must be 3-16 lowercase alphanumeric characters or hyphens, starting with a letter and ending with an alphanumeric character."
  }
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

  validation {
    condition     = length(trimspace(var.owner)) >= 2 && length(var.owner) <= 64
    error_message = "owner must be between 2 and 64 characters."
  }
}

variable "vpc_id" {
  description = "ID of the VPC where security groups will be created."
  type        = string

  validation {
    condition     = can(regex("^vpc-[0-9a-f]+$", var.vpc_id))
    error_message = "vpc_id must be a valid AWS VPC ID (e.g., vpc-0123456789abcdef0)."
  }
}

variable "vpc_cidr" {
  description = "IPv4 CIDR block of the VPC (used to derive the exact VPC DNS resolver IP for least-privilege app DNS egress)."
  type        = string

  validation {
    condition     = can(cidrhost(var.vpc_cidr, 0)) && tonumber(split("/", var.vpc_cidr)[1]) >= 16 && tonumber(split("/", var.vpc_cidr)[1]) <= 24
    error_message = "vpc_cidr must be a valid IPv4 CIDR block between /16 and /24."
  }
}

variable "alb_http_port" {
  description = "HTTP listener port exposed on the Application Load Balancer security group."
  type        = number
  default     = 80

  validation {
    condition     = var.alb_http_port >= 1 && var.alb_http_port <= 65535
    error_message = "alb_http_port must be between 1 and 65535."
  }
}

variable "alb_https_port" {
  description = "HTTPS listener port exposed on the Application Load Balancer security group."
  type        = number
  default     = 443

  validation {
    condition     = var.alb_https_port >= 1 && var.alb_https_port <= 65535
    error_message = "alb_https_port must be between 1 and 65535."
  }
}

variable "app_port" {
  description = "TCP port on which the containerized FastAPI application listens inside private EC2 instances."
  type        = number
  default     = 8000

  validation {
    condition     = var.app_port >= 1024 && var.app_port <= 65535
    error_message = "app_port must be an unprivileged TCP port between 1024 and 65535."
  }
}

variable "db_port" {
  description = "TCP port used by Amazon RDS PostgreSQL."
  type        = number
  default     = 5432

  validation {
    condition     = var.db_port >= 1 && var.db_port <= 65535
    error_message = "db_port must be between 1 and 65535."
  }
}

variable "enable_alb_http_ingress" {
  description = "Allow inbound HTTP traffic on the ALB security group (required for HTTP-to-HTTPS redirects or dev CloudFront origin without ACM)."
  type        = bool
  default     = true
}

variable "enable_alb_https_ingress" {
  description = "Allow inbound HTTPS traffic on the ALB security group."
  type        = bool
  default     = true
}

variable "restrict_alb_to_cloudfront" {
  description = "If true, restricts ALB inbound rules to the AWS-managed CloudFront origin-facing prefix list instead of alb_ingress_cidrs."
  type        = bool
  default     = false
}

variable "alb_ingress_cidrs" {
  description = "Allowed IPv4 CIDR blocks for ALB inbound HTTP/HTTPS when restrict_alb_to_cloudfront is false. Never used for application or database tiers."
  type        = list(string)
  default     = ["0.0.0.0/0"]

  validation {
    condition     = length(var.alb_ingress_cidrs) > 0 && alltrue([for cidr in var.alb_ingress_cidrs : can(cidrhost(cidr, 0))])
    error_message = "alb_ingress_cidrs must contain at least one valid IPv4 CIDR block."
  }
}

variable "enable_app_ssm_role" {
  description = "Create a least-privilege IAM role and instance profile for private EC2 instances with AWS Systems Manager Session Manager enabled (zero SSH)."
  type        = bool
  default     = true
}

variable "app_secrets_arns" {
  description = "Optional list of exact AWS Secrets Manager secret ARNs the application EC2 role may read (wired in Phase 3.6). Wildcard '*' is rejected."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for arn in var.app_secrets_arns : can(regex("^arn:aws[a-z-]*:secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:.+$", arn))])
    error_message = "Every entry in app_secrets_arns must be a specific AWS Secrets Manager secret ARN (wildcards like '*' are not permitted)."
  }
}

variable "app_s3_artifact_arns" {
  description = "Optional list of exact S3 object/prefix ARNs the application EC2 role may read for deployment bundles (wired in Phase 3.7). Bucket-wide wildcards are rejected."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for arn in var.app_s3_artifact_arns : can(regex("^arn:aws[a-z-]*:s3:::[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]/.+$", arn))])
    error_message = "Every entry in app_s3_artifact_arns must specify an exact S3 bucket and object/prefix path (e.g., arn:aws:s3:::my-bucket/artifacts/*)."
  }
}

variable "app_log_group_arns" {
  description = "Optional list of exact CloudWatch Log Group ARNs the application EC2 role may publish logs to (wired in Phase 3.8). Wildcard '*' is rejected."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for arn in var.app_log_group_arns : can(regex("^arn:aws[a-z-]*:logs:[a-z0-9-]+:[0-9]{12}:log-group:[^*]+$", arn))])
    error_message = "Every entry in app_log_group_arns must be a specific CloudWatch Log Group ARN without wildcards."
  }
}

variable "enable_kms_cmk" {
  description = "If true, creates a dedicated AWS KMS Customer Managed Key (~$1.00/month) for application data encryption. If false, downstream modules use AWS-managed encryption ($0/month key fee)."
  type        = bool
  default     = false
}

variable "kms_deletion_window_in_days" {
  description = "Waiting period in days before a scheduled KMS CMK deletion completes (7-30 days)."
  type        = number
  default     = 7

  validation {
    condition     = var.kms_deletion_window_in_days >= 7 && var.kms_deletion_window_in_days <= 30
    error_message = "kms_deletion_window_in_days must be between 7 and 30."
  }
}

variable "tags" {
  description = "Additional tags merged onto all security resources."
  type        = map(string)
  default     = {}
}
