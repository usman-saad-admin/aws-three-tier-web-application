output "application_url" {
  description = "Primary HTTPS CloudFront URL for the production CloudTrack web application."
  value       = "https://${module.storage_cdn.cloudfront_domain_name}"
}

output "cloudfront_distribution_id" {
  description = "CloudFront distribution ID for cache invalidation."
  value       = module.storage_cdn.cloudfront_distribution_id
}

output "static_bucket_name" {
  description = "Private S3 bucket for production frontend assets."
  value       = module.storage_cdn.static_bucket_name
}

output "app_artifacts_bucket_name" {
  description = "Private S3 bucket for production backend Docker bundles."
  value       = module.storage_cdn.app_artifacts_bucket_name
}

output "alb_dns_name" {
  description = "Production ALB DNS name."
  value       = module.alb.alb_dns_name
}

output "asg_name" {
  description = "Production Auto Scaling Group name."
  value       = module.compute.asg_name
}

output "app_log_group_name" {
  description = "CloudWatch Log Group receiving production FastAPI logs."
  value       = module.compute.app_log_group_name
}

output "rds_endpoint" {
  description = "Private production Multi-AZ RDS PostgreSQL endpoint."
  value       = module.rds.db_endpoint
}

output "rds_secret_arn" {
  description = "AWS Secrets Manager ARN holding production RDS credentials."
  value       = module.rds.db_master_user_secret_arn
}

output "vpc_id" {
  description = "Production VPC ID."
  value       = module.networking.vpc_id
}

output "nat_gateway_public_ips" {
  description = "Elastic IPs assigned to production Multi-AZ NAT Gateways."
  value       = module.networking.nat_gateway_public_ips
}

output "sns_alerts_topic_arn" {
  description = "SNS topic ARN for production CloudWatch alarms."
  value       = module.monitoring.sns_alerts_topic_arn
}

output "cloudtrail_bucket_name" {
  description = "Encrypted S3 bucket receiving production CloudTrail audit logs."
  value       = module.monitoring.cloudtrail_bucket_name
}
