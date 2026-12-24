output "alb_id" {
  description = "ID of the Application Load Balancer."
  value       = aws_lb.main.id
}

output "alb_arn" {
  description = "ARN of the Application Load Balancer."
  value       = aws_lb.main.arn
}

output "alb_arn_suffix" {
  description = "ARN suffix of the ALB used as a CloudWatch metric dimension."
  value       = aws_lb.main.arn_suffix
}

output "alb_dns_name" {
  description = "DNS hostname of the Application Load Balancer."
  value       = aws_lb.main.dns_name
}

output "alb_zone_id" {
  description = "Canonical hosted zone ID of the ALB (for Route 53 alias records)."
  value       = aws_lb.main.zone_id
}

output "target_group_arn" {
  description = "ARN of the FastAPI application Target Group."
  value       = aws_lb_target_group.app.arn
}

output "target_group_arn_suffix" {
  description = "ARN suffix of the Target Group used as a CloudWatch metric dimension."
  value       = aws_lb_target_group.app.arn_suffix
}

output "http_listener_arn" {
  description = "ARN of the HTTP listener (null when disabled)."
  value       = var.enable_http_listener ? aws_lb_listener.http[0].arn : null
}

output "https_listener_arn" {
  description = "ARN of the HTTPS listener (null when acm_certificate_arn is not provided)."
  value       = local.has_https_listener ? aws_lb_listener.https[0].arn : null
}
