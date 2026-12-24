variable "project_name" {
  description = "Short project identifier used for consistent naming and tagging."
  type        = string
  default     = "cloudtrack"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,14}[a-z0-9]$", var.project_name))
    error_message = "project_name must be 3-16 lowercase alphanumeric characters or hyphens."
  }
}

variable "environment" {
  description = "Environment identifier for this root stack."
  type        = string
  default     = "prod"

  validation {
    condition     = var.environment == "prod"
    error_message = "This root configuration is strictly scoped to the prod environment."
  }
}

variable "aws_region" {
  description = "AWS region for the production environment."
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
}

# --- Networking (Multi-AZ HA) ---
variable "vpc_cidr" {
  description = "IPv4 CIDR block for the production VPC."
  type        = string
  default     = "10.0.0.0/16"
}

variable "availability_zones" {
  description = "Two Availability Zones for the production VPC."
  type        = list(string)
  default     = ["us-east-1a", "us-east-1b"]
}

variable "public_subnet_cidrs" {
  description = "CIDR blocks for the two public subnets."
  type        = list(string)
  default     = ["10.0.1.0/24", "10.0.2.0/24"]
}

variable "private_app_subnet_cidrs" {
  description = "CIDR blocks for the two private application subnets."
  type        = list(string)
  default     = ["10.0.11.0/24", "10.0.12.0/24"]
}

variable "private_db_subnet_cidrs" {
  description = "CIDR blocks for the two isolated private database subnets."
  type        = list(string)
  default     = ["10.0.21.0/24", "10.0.22.0/24"]
}

variable "enable_nat_gateway" {
  description = "Enable NAT Gateway(s) for private application egress."
  type        = bool
  default     = true
}

variable "single_nat_gateway" {
  description = "Production HA default: false provisions 1 NAT Gateway per AZ (~$73/mo incl. 2 EIPs)."
  type        = bool
  default     = false
}

variable "enable_s3_gateway_endpoint" {
  description = "Enable free ($0/hr) S3 Gateway VPC Endpoint for private app subnets."
  type        = bool
  default     = true
}

variable "enable_flow_logs" {
  description = "Enable VPC Flow Logs to CloudWatch Logs."
  type        = bool
  default     = true
}

variable "flow_log_traffic_type" {
  description = "Traffic type for production VPC Flow Logs."
  type        = string
  default     = "ALL"
}

variable "flow_log_retention_days" {
  description = "CloudWatch Logs retention period in days for production VPC Flow Logs."
  type        = number
  default     = 30
}

# --- Security & ALB ---
variable "alb_http_port" {
  description = "HTTP listener port on the ALB security group."
  type        = number
  default     = 80
}

variable "alb_https_port" {
  description = "HTTPS listener port on the ALB security group."
  type        = number
  default     = 443
}

variable "app_port" {
  description = "TCP port for the private FastAPI application tier."
  type        = number
  default     = 8000
}

variable "db_port" {
  description = "TCP port for Amazon RDS PostgreSQL."
  type        = number
  default     = 5432
}

variable "restrict_alb_to_cloudfront" {
  description = "Production default: true restricts ALB inbound strictly to AWS CloudFront origin-facing PoPs (55/60 SG rules)."
  type        = bool
  default     = true
}

variable "alb_ingress_cidrs" {
  description = "Allowed IPv4 CIDRs for ALB ingress if restrict_alb_to_cloudfront is false."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "enable_origin_verify_header" {
  description = "Enforce X-Origin-Verify shared header between CloudFront and ALB."
  type        = bool
  default     = true
}

variable "alb_acm_certificate_arn" {
  description = "Optional ACM certificate ARN in us-east-1 for end-to-end CloudFront -> ALB HTTPS (443)."
  type        = string
  default     = null
}

variable "cloudfront_acm_certificate_arn" {
  description = "Optional ACM certificate ARN in us-east-1 for custom CloudFront domain aliases."
  type        = string
  default     = null
}

variable "custom_domain_aliases" {
  description = "Optional list of custom CNAMEs for production CloudFront distribution."
  type        = list(string)
  default     = []
}

variable "enable_kms_cmk" {
  description = "Create a dedicated KMS Customer Managed Key (~$1.00/mo) for production encryption."
  type        = bool
  default     = true
}

# --- Compute & Auto Scaling ---
variable "ec2_instance_type" {
  description = "EC2 instance type for production ASG (t3.small ~$0.0208/hr)."
  type        = string
  default     = "t3.small"
}

variable "asg_min_size" {
  description = "Minimum EC2 instances across 2 AZs in production."
  type        = number
  default     = 2
}

variable "asg_desired_capacity" {
  description = "Desired EC2 instances in production."
  type        = number
  default     = 2
}

variable "asg_max_size" {
  description = "Maximum EC2 instances in production."
  type        = number
  default     = 6
}

variable "app_log_retention_days" {
  description = "CloudWatch Logs retention period in days for production FastAPI logs."
  type        = number
  default     = 30
}

# --- Database (Multi-AZ RDS PostgreSQL) ---
variable "rds_instance_class" {
  description = "RDS instance class for production (db.t4g.small Multi-AZ)."
  type        = string
  default     = "db.t4g.small"
}

variable "rds_allocated_storage" {
  description = "Initial encrypted gp3 RDS storage in GB."
  type        = number
  default     = 50
}

variable "rds_multi_az" {
  description = "Production default: true enables synchronous Multi-AZ standby replica."
  type        = bool
  default     = true
}

variable "rds_deletion_protection" {
  description = "Production default: true prevents accidental database deletion."
  type        = bool
  default     = true
}

variable "db_name" {
  description = "Initial PostgreSQL database name."
  type        = string
  default     = "cloudtrack"
}

variable "db_username" {
  description = "Master PostgreSQL username (password managed automatically by AWS Secrets Manager)."
  type        = string
  default     = "cloudtrack_admin"
}

# --- Storage, CDN & Monitoring ---
variable "cloudfront_price_class" {
  description = "CloudFront price class."
  type        = string
  default     = "PriceClass_100"
}

variable "alert_email" {
  description = "Optional production on-call email address subscribed to SNS alarm notifications."
  type        = string
  default     = null
}

variable "enable_cloudtrail" {
  description = "Enable AWS CloudTrail management event audit trail."
  type        = bool
  default     = true
}

variable "additional_tags" {
  description = "Optional extra tags merged onto all production resources."
  type        = map(string)
  default     = {}
}
