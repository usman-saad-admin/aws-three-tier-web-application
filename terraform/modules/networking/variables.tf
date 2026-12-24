variable "project_name" {
  description = "Short project identifier used for consistent naming and tagging."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,14}[a-z0-9]$", var.project_name))
    error_message = "project_name must be 3-16 lowercase alphanumeric characters or hyphens, starting with a letter and ending with an alphanumeric character."
  }
}

variable "environment" {
  description = "Deployment environment name (e.g., dev, staging, prod)."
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

variable "vpc_cidr" {
  description = "IPv4 CIDR block for the custom VPC."
  type        = string
  default     = "10.0.0.0/16"

  validation {
    condition     = can(cidrhost(var.vpc_cidr, 0)) && tonumber(split("/", var.vpc_cidr)[1]) >= 16 && tonumber(split("/", var.vpc_cidr)[1]) <= 24
    error_message = "vpc_cidr must be a valid IPv4 CIDR block with a prefix length between /16 and /24."
  }
}

variable "availability_zones" {
  description = "Optional list of exactly two Availability Zones. If empty, the first two available AZs in the active region are selected automatically."
  type        = list(string)
  default     = []

  validation {
    condition     = (length(var.availability_zones) == 0 || length(var.availability_zones) == 2) && length(distinct(var.availability_zones)) == length(var.availability_zones)
    error_message = "availability_zones must either be empty (auto-discover 2 AZs) or contain exactly 2 distinct Availability Zones."
  }
}

variable "public_subnet_cidrs" {
  description = "List of two IPv4 CIDR blocks for the public subnets (ALB and optional NAT Gateways)."
  type        = list(string)
  default     = ["10.0.1.0/24", "10.0.2.0/24"]

  validation {
    condition     = length(var.public_subnet_cidrs) == 2 && alltrue([for cidr in var.public_subnet_cidrs : can(cidrhost(cidr, 0))])
    error_message = "public_subnet_cidrs must contain exactly 2 valid IPv4 CIDR blocks."
  }
}

variable "private_app_subnet_cidrs" {
  description = "List of two IPv4 CIDR blocks for the private application subnets (EC2 Auto Scaling Group)."
  type        = list(string)
  default     = ["10.0.11.0/24", "10.0.12.0/24"]

  validation {
    condition     = length(var.private_app_subnet_cidrs) == 2 && alltrue([for cidr in var.private_app_subnet_cidrs : can(cidrhost(cidr, 0))])
    error_message = "private_app_subnet_cidrs must contain exactly 2 valid IPv4 CIDR blocks."
  }
}

variable "private_db_subnet_cidrs" {
  description = "List of two IPv4 CIDR blocks for the isolated private database subnets (Amazon RDS)."
  type        = list(string)
  default     = ["10.0.21.0/24", "10.0.22.0/24"]

  validation {
    condition     = length(var.private_db_subnet_cidrs) == 2 && alltrue([for cidr in var.private_db_subnet_cidrs : can(cidrhost(cidr, 0))])
    error_message = "private_db_subnet_cidrs must contain exactly 2 valid IPv4 CIDR blocks."
  }
}

variable "enable_nat_gateway" {
  description = "Enable NAT Gateway(s) for private application subnet outbound internet access. Cost driver: ~$0.045/hr + $0.005/hr EIP per NAT Gateway."
  type        = bool
  default     = true
}

variable "single_nat_gateway" {
  description = "When enable_nat_gateway is true: true provisions 1 shared NAT Gateway (cost-optimized dev); false provisions 1 NAT Gateway per AZ (HA prod)."
  type        = bool
  default     = true
}

variable "enable_s3_gateway_endpoint" {
  description = "Provision a free ($0/hr, $0/GB) S3 Gateway VPC Endpoint attached to private application route tables."
  type        = bool
  default     = true
}

variable "enable_flow_logs" {
  description = "Enable VPC Flow Logs publishing to CloudWatch Logs for network auditing and troubleshooting."
  type        = bool
  default     = true
}

variable "flow_log_traffic_type" {
  description = "Type of traffic captured by VPC Flow Logs: ALL, ACCEPT, or REJECT (REJECT minimizes CloudWatch log ingestion cost in dev)."
  type        = string
  default     = "REJECT"

  validation {
    condition     = contains(["ALL", "ACCEPT", "REJECT"], var.flow_log_traffic_type)
    error_message = "flow_log_traffic_type must be one of: ALL, ACCEPT, REJECT."
  }
}

variable "flow_log_retention_days" {
  description = "CloudWatch Logs retention period in days for VPC Flow Logs (must match an AWS-supported retention value)."
  type        = number
  default     = 7

  validation {
    condition = contains(
      [1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653],
      var.flow_log_retention_days
    )
    error_message = "flow_log_retention_days must be a valid CloudWatch Logs retention period (e.g., 7, 14, 30, 90)."
  }
}

variable "flow_log_kms_key_arn" {
  description = "Optional KMS key ARN to encrypt the VPC Flow Logs CloudWatch Log Group (null uses AWS-managed encryption at no extra KMS key cost)."
  type        = string
  default     = null
}

variable "tags" {
  description = "Additional tags merged onto all networking resources."
  type        = map(string)
  default     = {}
}
