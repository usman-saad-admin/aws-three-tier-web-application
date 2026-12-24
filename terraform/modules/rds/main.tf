locals {
  name_prefix = "${var.project_name}-${var.environment}"

  common_tags = merge(
    {
      Project     = var.project_name
      Environment = var.environment
      Owner       = var.owner
      Component   = "database"
      ManagedBy   = "terraform"
    },
    var.tags
  )
}

# ==============================================================================
# DB Subnet Group (Strictly Isolated Private DB Subnets Across Two AZs)
# ==============================================================================
resource "aws_db_subnet_group" "main" {
  name        = "${local.name_prefix}-db-subnet-group"
  description = "Isolated private database subnets for ${local.name_prefix} PostgreSQL"
  subnet_ids  = var.private_db_subnet_ids

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-db-subnet-group"
    Tier = "private-db"
  })
}

# ==============================================================================
# PostgreSQL 16 Parameter Group (Enforce TLS in Transit & Connection Auditing)
# ==============================================================================
resource "aws_db_parameter_group" "postgres16" {
  name_prefix = "${local.name_prefix}-pg16-"
  family      = "postgres16"
  description = "Hardened PostgreSQL 16 parameter group enforcing TLS connections for ${local.name_prefix}"

  parameter {
    name  = "rds.force_ssl"
    value = "1"
  }

  parameter {
    name  = "log_connections"
    value = "1"
  }

  parameter {
    name  = "log_disconnections"
    value = "1"
  }

  lifecycle {
    create_before_destroy = true
  }

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-pg16-params"
  })
}

# ==============================================================================
# Amazon RDS PostgreSQL Instance (Private, Encrypted, Secrets Manager Native)
# manage_master_user_password = true ensures the database password is generated
# and stored solely in AWS Secrets Manager and NEVER enters Terraform state.
# ==============================================================================
resource "aws_db_instance" "postgres" {
  identifier = "${local.name_prefix}-postgres"

  engine         = "postgres"
  engine_version = var.engine_version
  instance_class = var.instance_class

  allocated_storage     = var.allocated_storage
  max_allocated_storage = var.max_allocated_storage
  storage_type          = "gp3"
  storage_encrypted     = true
  kms_key_id            = var.kms_key_arn

  db_name  = var.db_name
  username = var.db_username
  port     = var.db_port

  # Zero-secret-in-state: AWS RDS creates & manages the Secrets Manager secret directly
  manage_master_user_password   = true
  master_user_secret_kms_key_id = var.kms_key_arn

  # Network & security isolation
  db_subnet_group_name   = aws_db_subnet_group.main.name
  vpc_security_group_ids = [var.db_security_group_id]
  parameter_group_name   = aws_db_parameter_group.postgres16.name
  publicly_accessible    = false
  multi_az               = var.multi_az
  ca_cert_identifier     = "rds-ca-rsa2048-g1"

  # Maintenance, backups & observability
  backup_retention_period         = var.backup_retention_period
  backup_window                   = "03:00-04:00"
  maintenance_window              = "sun:04:30-sun:05:30"
  auto_minor_version_upgrade      = true
  copy_tags_to_snapshot           = true
  delete_automated_backups        = var.skip_final_snapshot
  deletion_protection             = var.deletion_protection
  skip_final_snapshot             = var.skip_final_snapshot
  final_snapshot_identifier       = var.skip_final_snapshot ? null : "${local.name_prefix}-postgres-final"
  enabled_cloudwatch_logs_exports = var.enabled_cloudwatch_logs_exports

  performance_insights_enabled          = var.enable_performance_insights
  performance_insights_retention_period = var.enable_performance_insights ? 7 : null

  lifecycle {
    precondition {
      condition     = var.max_allocated_storage == 0 || var.max_allocated_storage >= var.allocated_storage
      error_message = "max_allocated_storage must be 0 (disabled) or >= allocated_storage."
    }
  }

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-postgres"
    Tier = "private-db"
  })
}
