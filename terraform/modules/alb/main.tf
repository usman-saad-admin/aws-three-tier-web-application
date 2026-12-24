locals {
  name_prefix = "${var.project_name}-${var.environment}"

  # AWS ALB Target Group name_prefix has a strict 6-character limit
  tg_name_prefix = "${substr(replace(var.project_name, "-", ""), 0, 5)}-"

  has_https_listener = var.acm_certificate_arn != null
  enforce_header     = var.enable_origin_verify_header && var.origin_verify_header_value != null

  common_tags = merge(
    {
      Project     = var.project_name
      Environment = var.environment
      Owner       = var.owner
      Component   = "alb"
      ManagedBy   = "terraform"
    },
    var.tags
  )
}

# ==============================================================================
# Application Load Balancer (Public Subnets Across Two AZs)
# ==============================================================================
resource "aws_lb" "main" {
  name               = "${local.name_prefix}-alb"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [var.alb_security_group_id]
  subnets            = var.public_subnet_ids

  # Security hardening: drop malformed HTTP headers to prevent request smuggling
  drop_invalid_header_fields = true
  enable_deletion_protection = var.enable_deletion_protection
  idle_timeout               = 60

  dynamic "access_logs" {
    for_each = var.enable_access_logs && var.access_logs_bucket_name != null ? [1] : []

    content {
      bucket  = var.access_logs_bucket_name
      prefix  = "${local.name_prefix}-alb"
      enabled = true
    }
  }

  lifecycle {
    precondition {
      condition     = var.enable_http_listener || local.has_https_listener
      error_message = "Either enable_http_listener must be true or acm_certificate_arn must be provided so the ALB has at least one active listener."
    }

    precondition {
      condition     = var.health_check_timeout < var.health_check_interval
      error_message = "health_check_timeout must be strictly less than health_check_interval."
    }
  }

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-alb"
  })
}

# ==============================================================================
# Target Group (Forwards to Private EC2 FastAPI Containers on app_port)
# ==============================================================================
resource "aws_lb_target_group" "app" {
  name_prefix          = local.tg_name_prefix
  port                 = var.app_port
  protocol             = "HTTP"
  target_type          = "instance"
  vpc_id               = var.vpc_id
  deregistration_delay = var.deregistration_delay

  health_check {
    enabled             = true
    path                = var.health_check_path
    protocol            = "HTTP"
    port                = "traffic-port"
    matcher             = "200"
    interval            = var.health_check_interval
    timeout             = var.health_check_timeout
    healthy_threshold   = var.healthy_threshold
    unhealthy_threshold = var.unhealthy_threshold
  }

  lifecycle {
    create_before_destroy = true
  }

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-tg-app"
  })
}

# ==============================================================================
# HTTP (80) Listener:
# - When ACM HTTPS listener is enabled: permanently redirects HTTP -> HTTPS (301)
# - When no ACM cert (dev default): enforces X-Origin-Verify (403 default) or forwards
# ==============================================================================
resource "aws_lb_listener" "http" {
  count = var.enable_http_listener ? 1 : 0

  load_balancer_arn = aws_lb.main.arn
  port              = 80
  protocol          = "HTTP"

  dynamic "default_action" {
    for_each = local.has_https_listener ? [1] : []

    content {
      type = "redirect"

      redirect {
        port        = "443"
        protocol    = "HTTPS"
        status_code = "HTTP_301"
      }
    }
  }

  dynamic "default_action" {
    for_each = !local.has_https_listener && local.enforce_header ? [1] : []

    content {
      type = "fixed-response"

      fixed_response {
        content_type = "application/json"
        message_body = "{\"error\":\"Forbidden\",\"detail\":\"Direct ALB access is blocked. Route requests through CloudFront.\"}"
        status_code  = "403"
      }
    }
  }

  dynamic "default_action" {
    for_each = !local.has_https_listener && !local.enforce_header ? [1] : []

    content {
      type             = "forward"
      target_group_arn = aws_lb_target_group.app.arn
    }
  }

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-listener-http"
  })
}

resource "aws_lb_listener_rule" "http_origin_verify" {
  count = var.enable_http_listener && !local.has_https_listener && local.enforce_header ? 1 : 0

  listener_arn = aws_lb_listener.http[0].arn
  priority     = 10

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.app.arn
  }

  condition {
    http_header {
      http_header_name = var.origin_verify_header_name
      values           = [var.origin_verify_header_value]
    }
  }

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-http-origin-verify"
  })
}

# ==============================================================================
# HTTPS (443) Listener (Production End-to-End TLS when acm_certificate_arn is set)
# ==============================================================================
resource "aws_lb_listener" "https" {
  count = local.has_https_listener ? 1 : 0

  load_balancer_arn = aws_lb.main.arn
  port              = 443
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06"
  certificate_arn   = var.acm_certificate_arn

  dynamic "default_action" {
    for_each = local.enforce_header ? [1] : []

    content {
      type = "fixed-response"

      fixed_response {
        content_type = "application/json"
        message_body = "{\"error\":\"Forbidden\",\"detail\":\"Direct ALB access is blocked. Route requests through CloudFront.\"}"
        status_code  = "403"
      }
    }
  }

  dynamic "default_action" {
    for_each = !local.enforce_header ? [1] : []

    content {
      type             = "forward"
      target_group_arn = aws_lb_target_group.app.arn
    }
  }

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-listener-https"
  })
}

resource "aws_lb_listener_rule" "https_origin_verify" {
  count = local.has_https_listener && local.enforce_header ? 1 : 0

  listener_arn = aws_lb_listener.https[0].arn
  priority     = 10

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.app.arn
  }

  condition {
    http_header {
      http_header_name = var.origin_verify_header_name
      values           = [var.origin_verify_header_value]
    }
  }

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-https-origin-verify"
  })
}
