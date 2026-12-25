# ==============================================================================
# Data Source: Latest Official Amazon Linux 2023 AMI via SSM Parameter Store
# ==============================================================================
data "aws_ssm_parameter" "al2023_ami" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

locals {
  name_prefix = "${var.project_name}-${var.environment}"

  common_tags = merge(
    {
      Project     = var.project_name
      Environment = var.environment
      Owner       = var.owner
      Component   = "compute"
      ManagedBy   = "terraform"
    },
    var.tags
  )
}

# ==============================================================================
# Application Container CloudWatch Log Group (Owned by Compute — Cycle-Free DAG)
# ==============================================================================
resource "aws_cloudwatch_log_group" "app" {
  name              = "/${var.project_name}/${var.environment}/app"
  retention_in_days = var.log_retention_days
  kms_key_id        = var.kms_key_arn

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-app-logs"
  })
}

# ==============================================================================
# EC2 Launch Template (AL2023 + Docker + IMDSv2 Enforced + Zero Public IP)
# ==============================================================================
resource "aws_launch_template" "app" {
  name_prefix   = "${local.name_prefix}-lt-"
  description   = "Hardened Amazon Linux 2023 + Docker launch template for ${local.name_prefix}"
  image_id      = data.aws_ssm_parameter.al2023_ami.value
  instance_type = var.instance_type

  # Keyless administration via SSM Session Manager (no key_name / SSH key pair)
  iam_instance_profile {
    name = var.app_instance_profile_name
  }

  # Private subnet ENI: explicitly disable public IP assignment
  network_interfaces {
    associate_public_ip_address = false
    delete_on_termination       = true
    security_groups             = [var.app_security_group_id]
  }

  # Mandatory IMDSv2 (hop limit = 2 permits Docker containers to fetch IAM role credentials via IMDSv2)
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
    instance_metadata_tags      = "enabled"
  }

  # Encrypted gp3 EBS root volume
  block_device_mappings {
    device_name = "/dev/xvda"

    ebs {
      volume_size           = var.root_volume_size_gb
      volume_type           = "gp3"
      encrypted             = true
      kms_key_id            = var.kms_key_arn
      delete_on_termination = true
    }
  }

  monitoring {
    enabled = var.enable_detailed_monitoring
  }

  user_data = base64encode(templatefile("${path.module}/templates/user_data.sh.tftpl", {
    aws_region                = var.aws_region
    environment               = var.environment
    app_port                  = var.app_port
    db_secret_arn             = var.db_secret_arn
    db_host                   = var.db_host
    db_port                   = var.db_port
    db_name                   = var.db_name
    app_artifact_bucket_name  = var.app_artifact_bucket_name
    app_artifact_s3_key       = var.app_artifact_s3_key
    cloudwatch_log_group_name = aws_cloudwatch_log_group.app.name
  }))

  tag_specifications {
    resource_type = "instance"
    tags = merge(local.common_tags, {
      Name = "${local.name_prefix}-app-ec2"
      Tier = "private-app"
    })
  }

  tag_specifications {
    resource_type = "volume"
    tags = merge(local.common_tags, {
      Name = "${local.name_prefix}-app-ebs"
      Tier = "private-app"
    })
  }

  lifecycle {
    create_before_destroy = true

    precondition {
      condition     = var.min_size <= var.desired_capacity && var.desired_capacity <= var.max_size
      error_message = "ASG capacity must satisfy min_size <= desired_capacity <= max_size."
    }
  }

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-lt"
  })
}

# ==============================================================================
# Auto Scaling Group (Private Application Subnets Across Two AZs)
# ==============================================================================
resource "aws_autoscaling_group" "app" {
  name_prefix         = "${local.name_prefix}-asg-"
  vpc_zone_identifier = var.private_app_subnet_ids
  target_group_arns   = var.target_group_arns

  min_size         = var.min_size
  desired_capacity = var.desired_capacity
  max_size         = var.max_size

  health_check_type         = "ELB"
  health_check_grace_period = 300
  default_cooldown          = 300
  capacity_rebalance        = false

  launch_template {
    id      = aws_launch_template.app.id
    version = "$Latest"
  }

  instance_refresh {
    strategy = "Rolling"

    preferences {
      min_healthy_percentage = 50
      instance_warmup        = 180
    }
  }

  enabled_metrics = [
    "GroupMinSize",
    "GroupMaxSize",
    "GroupDesiredCapacity",
    "GroupInServiceInstances",
    "GroupTotalInstances",
  ]

  dynamic "tag" {
    for_each = merge(local.common_tags, {
      Name = "${local.name_prefix}-app-ec2"
      Tier = "private-app"
    })

    content {
      key                 = tag.key
      value               = tag.value
      propagate_at_launch = true
    }
  }

  lifecycle {
    create_before_destroy = true
    ignore_changes        = [desired_capacity]
  }
}

# ==============================================================================
# Target Tracking Scaling Policy (Scale Out/In on Average CPU Utilization)
# ==============================================================================
resource "aws_autoscaling_policy" "cpu_target_tracking" {
  name                   = "${local.name_prefix}-cpu-target-tracking"
  autoscaling_group_name = aws_autoscaling_group.app.name
  policy_type            = "TargetTrackingScaling"

  target_tracking_configuration {
    predefined_metric_specification {
      predefined_metric_type = "ASGAverageCPUUtilization"
    }
    target_value = var.cpu_target_value
  }
}
