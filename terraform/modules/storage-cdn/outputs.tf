output "static_bucket_name" {
  description = "Name of the private S3 static frontend assets bucket."
  value       = aws_s3_bucket.static_assets.id
}

output "static_bucket_arn" {
  description = "ARN of the private S3 static frontend assets bucket."
  value       = aws_s3_bucket.static_assets.arn
}

output "app_artifacts_bucket_name" {
  description = "Name of the private S3 bucket storing backend Docker deployment artifacts."
  value       = aws_s3_bucket.app_artifacts.id
}

output "app_artifacts_bucket_arn" {
  description = "ARN of the private S3 backend artifacts bucket."
  value       = aws_s3_bucket.app_artifacts.arn
}

output "cloudfront_distribution_id" {
  description = "ID of the CloudFront distribution (used for cache invalidations)."
  value       = aws_cloudfront_distribution.main.id
}

output "cloudfront_distribution_arn" {
  description = "ARN of the CloudFront distribution."
  value       = aws_cloudfront_distribution.main.arn
}

output "cloudfront_domain_name" {
  description = "HTTPS domain name of the CloudFront distribution (primary application URL)."
  value       = aws_cloudfront_distribution.main.domain_name
}
