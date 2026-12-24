output "application_url" {
  description = "Primary HTTPS CloudFront URL for the CloudTrack web application."
  value       = "https://${module.storage_cdn.cloudfront_domain_name}"
}

output "cloudfront_distribution_id" {
  description = "CloudFront distribution ID for cache invalidation."
  value       = module.storage_cdn.cloudfront_distribution_id
}

output "static_bucket_name" {
  description = "Private S3 bucket for frontend HTML/CSS/JS deployment."
  value       = module.storage_cdn.static_bucket_name
}

output "app_artifacts_bucket_name" {
  description = "Private S3 bucket for backend Docker bundle deployment."
  value       = module.storage_cdn.app_artifacts_bucket_name
}

output "alb_dns_name" {
  description = "Application Load Balancer DNS name (protected by CloudFront prefix list and X-Origin-Verify)."
  value       = module.alb.alb_dns_name
}

output "asg_name" {
  description = "Auto Scaling Group name."
  value       = module.compute.asg_name
}

output "app_log_group_name" {
  description = "CloudWatch Log Group receiving FastAPI container logs."
  value       = module.compute.app_log_group_name
}

output "rds_endpoint" {
  description = "Private Amazon RDS PostgreSQL endpoint (accessible only from private app tier)."
  value       = module.rds.db_endpoint
}

output "rds_secret_arn" {
  description = "AWS Secrets Manager ARN holding RDS PostgreSQL credentials."
  value       = module.rds.db_master_user_secret_arn
}

output "vpc_id" {
  description = "Development VPC ID."
  value       = module.networking.vpc_id
}

output "nat_gateway_public_ips" {
  description = "Elastic IP(s) assigned to NAT Gateway(s)."
  value       = module.networking.nat_gateway_public_ips
}

output "sns_alerts_topic_arn" {
  description = "SNS topic ARN for CloudWatch alarms."
  value       = module.monitoring.sns_alerts_topic_arn
}

output "cloudtrail_bucket_name" {
  description = "Encrypted S3 bucket receiving CloudTrail API audit logs."
  value       = module.monitoring.cloudtrail_bucket_name
}
