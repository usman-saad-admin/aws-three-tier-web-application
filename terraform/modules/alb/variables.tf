variable "project_name" {
  description = "Short project identifier used for consistent naming and tagging."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,14}[a-z0-9]$", var.project_name))
    error_message = "project_name must be 3-16 lowercase alphanumeric characters or hyphens."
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
}

variable "vpc_id" {
  description = "ID of the VPC where the ALB Target Group is created."
  type        = string

  validation {
    condition     = can(regex("^vpc-[0-9a-f]+$", var.vpc_id))
    error_message = "vpc_id must be a valid AWS VPC ID."
  }
}

variable "public_subnet_ids" {
  description = "List of at least two public subnet IDs across distinct Availability Zones for the internet-facing ALB."
  type        = list(string)

  validation {
    condition     = length(var.public_subnet_ids) >= 2
    error_message = "ALB requires at least two public subnets in different Availability Zones."
  }
}

variable "alb_security_group_id" {
  description = "Security Group ID attached to the Application Load Balancer."
  type        = string

  validation {
    condition     = can(regex("^sg-[0-9a-f]+$", var.alb_security_group_id))
    error_message = "alb_security_group_id must be a valid AWS Security Group ID."
  }
}

variable "app_port" {
  description = "TCP port on which private EC2 FastAPI containers listen."
  type        = number
  default     = 8000

  validation {
    condition     = var.app_port >= 1024 && var.app_port <= 65535
    error_message = "app_port must be between 1024 and 65535."
  }
}

variable "health_check_path" {
  description = "HTTP liveness path polled by the ALB Target Group."
  type        = string
  default     = "/api/health"

  validation {
    condition     = startswith(var.health_check_path, "/")
    error_message = "health_check_path must start with '/'."
  }
}

variable "health_check_interval" {
  description = "Seconds between ALB target health checks."
  type        = number
  default     = 30

  validation {
    condition     = var.health_check_interval >= 5 && var.health_check_interval <= 300
    error_message = "health_check_interval must be between 5 and 300 seconds."
  }
}

variable "health_check_timeout" {
  description = "Seconds before an ALB target health check times out."
  type        = number
  default     = 5

  validation {
    condition     = var.health_check_timeout >= 2 && var.health_check_timeout <= 120
    error_message = "health_check_timeout must be between 2 and 120 seconds."
  }
}

variable "healthy_threshold" {
  description = "Consecutive successful health checks required before marking a target healthy."
  type        = number
  default     = 2

  validation {
    condition     = var.healthy_threshold >= 2 && var.healthy_threshold <= 10
    error_message = "healthy_threshold must be between 2 and 10."
  }
}

variable "unhealthy_threshold" {
  description = "Consecutive failed health checks before marking a target unhealthy."
  type        = number
  default     = 3

  validation {
    condition     = var.unhealthy_threshold >= 2 && var.unhealthy_threshold <= 10
    error_message = "unhealthy_threshold must be between 2 and 10."
  }
}

variable "deregistration_delay" {
  description = "Connection draining period in seconds before removing a target from the ALB."
  type        = number
  default     = 30

  validation {
    condition     = var.deregistration_delay >= 0 && var.deregistration_delay <= 3600
    error_message = "deregistration_delay must be between 0 and 3600 seconds."
  }
}

variable "enable_deletion_protection" {
  description = "Prevent accidental ALB deletion (false in dev for clean terraform destroy; true in prod)."
  type        = bool
  default     = false
}

variable "acm_certificate_arn" {
  description = "Optional ACM certificate ARN in the ALB region. When provided, enables an HTTPS (443) listener with TLS 1.3/1.2 policy."
  type        = string
  default     = null

  validation {
    condition     = var.acm_certificate_arn == null || can(regex("^arn:aws[a-z-]*:acm:[a-z0-9-]+:[0-9]{12}:certificate/.+$", var.acm_certificate_arn))
    error_message = "acm_certificate_arn must be null or a valid AWS ACM certificate ARN."
  }
}

variable "enable_http_listener" {
  description = "Create an HTTP (80) listener. Automatically redirects to HTTPS (443) when acm_certificate_arn is set, or serves CloudFront origin traffic in dev."
  type        = bool
  default     = true
}

variable "enable_origin_verify_header" {
  description = "Require CloudFront's secret X-Origin-Verify HTTP header on ALB requests; reject direct bypass attempts with HTTP 403."
  type        = bool
  default     = true
}

variable "origin_verify_header_name" {
  description = "Custom HTTP header name injected by CloudFront and verified by the ALB listener."
  type        = string
  default     = "X-Origin-Verify"
}

variable "origin_verify_header_value" {
  description = "High-entropy shared secret expected in the CloudFront origin verification header."
  type        = string
  default     = null
  sensitive   = true
}

variable "enable_access_logs" {
  description = "Enable ALB access logs delivery to an S3 bucket (false in dev to avoid extra S3 writes; optional in prod)."
  type        = bool
  default     = false
}

variable "access_logs_bucket_name" {
  description = "S3 bucket name for ALB access logs (required only when enable_access_logs is true)."
  type        = string
  default     = null
}

variable "tags" {
  description = "Additional tags merged onto all ALB resources."
  type        = map(string)
  default     = {}
}
