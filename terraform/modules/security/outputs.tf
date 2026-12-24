output "alb_security_group_id" {
  description = "ID of the Application Load Balancer security group."
  value       = aws_security_group.alb.id
}

output "app_security_group_id" {
  description = "ID of the private application tier security group."
  value       = aws_security_group.app.id
}

output "db_security_group_id" {
  description = "ID of the isolated PostgreSQL database security group."
  value       = aws_security_group.db.id
}

output "app_iam_role_arn" {
  description = "ARN of the least-privilege EC2 IAM role (null if enable_app_ssm_role is false)."
  value       = var.enable_app_ssm_role ? aws_iam_role.app_ec2[0].arn : null
}

output "app_iam_role_name" {
  description = "Name of the least-privilege EC2 IAM role (null if enable_app_ssm_role is false)."
  value       = var.enable_app_ssm_role ? aws_iam_role.app_ec2[0].name : null
}

output "app_instance_profile_name" {
  description = "Name of the EC2 instance profile for Launch Templates (null if enable_app_ssm_role is false)."
  value       = var.enable_app_ssm_role ? aws_iam_instance_profile.app_ec2[0].name : null
}

output "app_instance_profile_arn" {
  description = "ARN of the EC2 instance profile (null if enable_app_ssm_role is false)."
  value       = var.enable_app_ssm_role ? aws_iam_instance_profile.app_ec2[0].arn : null
}

output "kms_key_arn" {
  description = "ARN of the optional application KMS CMK (null when using AWS-managed encryption)."
  value       = var.enable_kms_cmk ? aws_kms_key.app[0].arn : null
}

output "kms_key_id" {
  description = "Key ID of the optional application KMS CMK (null when using AWS-managed encryption)."
  value       = var.enable_kms_cmk ? aws_kms_key.app[0].key_id : null
}
