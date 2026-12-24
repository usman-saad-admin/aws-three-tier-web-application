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

variable "aws_region" {
  description = "AWS region passed to Docker awslogs driver and runtime boto3 clients."
  type        = string
}

variable "private_app_subnet_ids" {
  description = "List of two private application subnet IDs where EC2 instances launch (no public IPs)."
  type        = list(string)

  validation {
    condition     = length(var.private_app_subnet_ids) >= 2
    error_message = "Auto Scaling Group requires at least two private application subnets across Availability Zones."
  }
}

variable "app_security_group_id" {
  description = "Application tier Security Group ID attached to EC2 instances."
  type        = string

  validation {
    condition     = can(regex("^sg-[0-9a-f]+$", var.app_security_group_id))
    error_message = "app_security_group_id must be a valid AWS Security Group ID."
  }
}

variable "app_instance_profile_name" {
  description = "IAM Instance Profile name granting SSM Session Manager and least-privilege runtime permissions."
  type        = string
}

variable "target_group_arns" {
  description = "ALB Target Group ARNs to register Auto Scaling Group instances with."
  type        = list(string)
}

variable "instance_type" {
  description = "EC2 instance type (dev: t3.micro ~$0.0104/hr; prod: t3.small ~$0.0208/hr)."
  type        = string
  default     = "t3.micro"

  validation {
    condition     = can(regex("^[a-z][0-9][a-z]?\\.[a-z0-9]+$", var.instance_type))
    error_message = "instance_type must be a valid EC2 instance type (e.g., t3.micro, t3.small)."
  }
}

variable "root_volume_size_gb" {
  description = "Encrypted gp3 root EBS volume size in GB (12 GB minimum recommended for AL2023 + Docker)."
  type        = number
  default     = 12

  validation {
    condition     = var.root_volume_size_gb >= 8 && var.root_volume_size_gb <= 100
    error_message = "root_volume_size_gb must be between 8 and 100 GB."
  }
}

variable "kms_key_arn" {
  description = "Optional KMS CMK ARN for EBS root volume encryption (null uses AWS-managed aws/ebs key at $0 key fee)."
  type        = string
  default     = null
}

variable "min_size" {
  description = "Minimum EC2 instance count in the Auto Scaling Group."
  type        = number
  default     = 1

  validation {
    condition     = var.min_size >= 0 && var.min_size <= 10
    error_message = "min_size must be between 0 and 10."
  }
}

variable "desired_capacity" {
  description = "Desired EC2 instance count in the Auto Scaling Group."
  type        = number
  default     = 1

  validation {
    condition     = var.desired_capacity >= 0 && var.desired_capacity <= 10
    error_message = "desired_capacity must be between 0 and 10."
  }
}

variable "max_size" {
  description = "Maximum EC2 instance count in the Auto Scaling Group."
  type        = number
  default     = 2

  validation {
    condition     = var.max_size >= 1 && var.max_size <= 20
    error_message = "max_size must be between 1 and 20."
  }
}

variable "cpu_target_value" {
  description = "Target average CPU utilization percentage for ASG target tracking scaling."
  type        = number
  default     = 65

  validation {
    condition     = var.cpu_target_value >= 20 && var.cpu_target_value <= 90
    error_message = "cpu_target_value must be between 20 and 90."
  }
}

variable "enable_detailed_monitoring" {
  description = "Enable 1-minute EC2 CloudWatch detailed monitoring (~$2.10/instance/mo; keep false in dev)."
  type        = bool
  default     = false
}

variable "app_port" {
  description = "Container and host port exposed by the FastAPI backend."
  type        = number
  default     = 8000
}

variable "db_secret_arn" {
  description = "AWS Secrets Manager ARN containing RDS PostgreSQL credentials (fetched at runtime via IAM role)."
  type        = string
}

variable "db_host" {
  description = "RDS PostgreSQL endpoint hostname (non-sensitive)."
  type        = string
}

variable "db_port" {
  description = "RDS PostgreSQL TCP port."
  type        = number
  default     = 5432
}

variable "db_name" {
  description = "RDS PostgreSQL database name."
  type        = string
  default     = "cloudtrack"
}

variable "app_artifact_bucket_name" {
  description = "Private S3 bucket name storing the backend Docker application bundle."
  type        = string
}

variable "app_artifact_s3_key" {
  description = "S3 object key for the compressed backend Docker application tarball."
  type        = string
  default     = "artifacts/cloudtrack-backend.tar.gz"
}

variable "log_retention_days" {
  description = "CloudWatch Logs retention period in days for application container logs (7 in dev; 30 in prod)."
  type        = number
  default     = 7

  validation {
    condition = contains(
      [1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653],
      var.log_retention_days
    )
    error_message = "log_retention_days must be a valid AWS CloudWatch Logs retention period."
  }
}

variable "tags" {
  description = "Additional tags merged onto all compute resources."
  type        = map(string)
  default     = {}
}
