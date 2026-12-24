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
  default     = "dev"

  validation {
    condition     = var.environment == "dev"
    error_message = "This root configuration is strictly scoped to the dev environment."
  }
}

variable "aws_region" {
  description = "AWS region for the development environment."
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

# --- Networking ---
variable "vpc_cidr" {
  description = "IPv4 CIDR block for the development VPC."
  type        = string
  default     = "10.0.0.0/16"
}

variable "availability_zones" {
  description = "Two Availability Zones for the development VPC."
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
  description = "Enable NAT Gateway for private app egress (~$0.045/hr + $0.005/hr EIP). Set false for zero-NAT testing."
  type        = bool
  default     = true
}

variable "single_nat_gateway" {
  description = "Cost control: keep true in dev to provision only ONE shared NAT Gateway instead of two."
  type        = bool
  default     = true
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
  description = "Traffic type for VPC Flow Logs (REJECT recommended in dev to minimize CloudWatch log ingestion cost)."
  type        = string
  default     = "REJECT"
}

variable "flow_log_retention_days" {
  description = "CloudWatch Logs retention period in days for dev VPC Flow Logs."
  type        = number
  default     = 7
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

variable "enable_alb_http_ingress" {
  description = "Allow inbound HTTP on the ALB security group."
  type        = bool
  default     = true
}

variable "enable_alb_https_ingress" {
  description = "Allow inbound HTTPS on the ALB security group (set false if enabling restrict_alb_to_cloudfront on HTTP-only dev origin)."
  type        = bool
  default     = false
}

variable "restrict_alb_to_cloudfront" {
  description = "If true, restrict ALB inbound strictly to AWS CloudFront origin-facing PoPs (55/60 rules on HTTP 80)."
  type        = bool
  default     = true
}

variable "alb_ingress_cidrs" {
  description = "Allowed IPv4 CIDRs for ALB ingress when restrict_alb_to_cloudfront is false."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "enable_origin_verify_header" {
  description = "Enforce X-Origin-Verify shared header between CloudFront and ALB (blocks direct ALB bypass with 403)."
  type        = bool
  default     = true
}

variable "alb_acm_certificate_arn" {
  description = "Optional ACM certificate ARN for HTTPS on the ALB (null in dev uses HTTP origin behind HTTPS CloudFront)."
  type        = string
  default     = null
}

variable "enable_kms_cmk" {
  description = "Create an optional KMS Customer Managed Key (~$1.00/mo). Keep false in dev to use free AWS-managed encryption."
  type        = bool
  default     = false
}

# --- Compute & Auto Scaling ---
variable "ec2_instance_type" {
  description = "EC2 instance type for dev Auto Scaling Group (t3.micro ~$0.0104/hr)."
  type        = string
  default     = "t3.micro"
}

variable "asg_min_size" {
  description = "Minimum EC2 instances in dev ASG."
  type        = number
  default     = 1
}

variable "asg_desired_capacity" {
  description = "Desired EC2 instances in dev ASG."
  type        = number
  default     = 1
}

variable "asg_max_size" {
  description = "Maximum EC2 instances in dev ASG."
  type        = number
  default     = 2
}

variable "app_log_retention_days" {
  description = "CloudWatch Logs retention period in days for FastAPI container logs."
  type        = number
  default     = 7
}

# --- Database (RDS PostgreSQL) ---
variable "rds_instance_class" {
  description = "RDS instance class for dev (db.t4g.micro ~$0.016/hr Single-AZ)."
  type        = string
  default     = "db.t4g.micro"
}

variable "rds_allocated_storage" {
  description = "Initial RDS gp3 storage in GB."
  type        = number
  default     = 20
}

variable "rds_multi_az" {
  description = "Multi-AZ RDS toggle (false in dev halves RDS cost)."
  type        = bool
  default     = false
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
  description = "CloudFront price class (PriceClass_100 = lowest cost)."
  type        = string
  default     = "PriceClass_100"
}

variable "alert_email" {
  description = "Optional email address to receive CloudWatch SNS alarm notifications."
  type        = string
  default     = null
}

variable "enable_cloudtrail" {
  description = "Enable AWS CloudTrail management event audit trail."
  type        = bool
  default     = true
}

variable "additional_tags" {
  description = "Optional extra tags merged onto all development resources."
  type        = map(string)
  default     = {}
}
