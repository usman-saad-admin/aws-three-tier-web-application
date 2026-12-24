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

variable "private_db_subnet_ids" {
  description = "List of two isolated private database subnet IDs across distinct Availability Zones."
  type        = list(string)

  validation {
    condition     = length(var.private_db_subnet_ids) >= 2
    error_message = "RDS DB Subnet Group requires at least two private database subnets across different Availability Zones."
  }
}

variable "db_security_group_id" {
  description = "Database Security Group ID restricting TCP 5432 strictly to the application tier."
  type        = string

  validation {
    condition     = can(regex("^sg-[0-9a-f]+$", var.db_security_group_id))
    error_message = "db_security_group_id must be a valid AWS Security Group ID."
  }
}

variable "engine_version" {
  description = "Amazon RDS PostgreSQL engine version (major '16' resolves to the latest supported PostgreSQL 16.x release)."
  type        = string
  default     = "16"
}

variable "instance_class" {
  description = "RDS instance class (dev: db.t4g.micro ~$0.016/hr; prod: db.t4g.small ~$0.064/hr Multi-AZ)."
  type        = string
  default     = "db.t4g.micro"

  validation {
    condition     = startswith(var.instance_class, "db.")
    error_message = "instance_class must start with 'db.' (e.g., db.t4g.micro, db.t4g.small)."
  }
}

variable "allocated_storage" {
  description = "Initial encrypted gp3 storage size in GB."
  type        = number
  default     = 20

  validation {
    condition     = var.allocated_storage >= 20 && var.allocated_storage <= 1000
    error_message = "allocated_storage must be between 20 and 1000 GB."
  }
}

variable "max_allocated_storage" {
  description = "Maximum storage autoscaling ceiling in GB (set 0 to disable storage autoscaling)."
  type        = number
  default     = 50

  validation {
    condition     = var.max_allocated_storage == 0 || var.max_allocated_storage >= 20
    error_message = "max_allocated_storage must be 0 (disabled) or >= 20 GB."
  }
}

variable "db_name" {
  description = "Initial PostgreSQL database name."
  type        = string
  default     = "cloudtrack"

  validation {
    condition     = can(regex("^[a-z][a-z0-9_]{1,30}$", var.db_name))
    error_message = "db_name must start with a letter and contain 2-31 lowercase letters, digits, or underscores."
  }
}

variable "db_username" {
  description = "Master PostgreSQL username (password is generated and managed exclusively by AWS Secrets Manager)."
  type        = string
  default     = "cloudtrack_admin"

  validation {
    condition     = can(regex("^[a-z][a-z0-9_]{2,30}$", var.db_username)) && !contains(["postgres", "admin", "root", "rdsadmin"], var.db_username)
    error_message = "db_username must be 3-31 lowercase letters/digits/underscores and avoid reserved names (postgres, admin, root, rdsadmin)."
  }
}

variable "db_port" {
  description = "PostgreSQL TCP port."
  type        = number
  default     = 5432
}

variable "multi_az" {
  description = "Deploy synchronous Multi-AZ standby replica (false in dev to halve RDS cost; true in prod for automatic AZ failover)."
  type        = bool
  default     = false
}

variable "backup_retention_period" {
  description = "Automated daily backup retention period in days (1 in dev; 7-35 in prod)."
  type        = number
  default     = 1

  validation {
    condition     = var.backup_retention_period >= 0 && var.backup_retention_period <= 35
    error_message = "backup_retention_period must be between 0 and 35 days."
  }
}

variable "deletion_protection" {
  description = "Prevent accidental RDS deletion (false in dev for clean terraform destroy; true in prod)."
  type        = bool
  default     = false
}

variable "skip_final_snapshot" {
  description = "Skip final snapshot on destroy (true in dev for clean teardown; false in prod)."
  type        = bool
  default     = true
}

variable "kms_key_arn" {
  description = "Optional KMS CMK ARN for RDS storage and RDS-managed Secrets Manager secret (null uses AWS-managed keys at $0 key fee)."
  type        = string
  default     = null
}

variable "enable_performance_insights" {
  description = "Enable RDS Performance Insights (7-day retention)."
  type        = bool
  default     = false
}

variable "enabled_cloudwatch_logs_exports" {
  description = "PostgreSQL log types exported to CloudWatch Logs."
  type        = list(string)
  default     = ["postgresql"]
}

variable "tags" {
  description = "Additional tags merged onto all RDS resources."
  type        = map(string)
  default     = {}
}
