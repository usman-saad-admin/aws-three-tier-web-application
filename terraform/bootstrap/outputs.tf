output "state_bucket_name" {
  description = "Name of the S3 bucket storing Terraform remote state and native S3 lockfiles."
  value       = aws_s3_bucket.terraform_state.id
}

output "state_bucket_arn" {
  description = "ARN of the Terraform remote state S3 bucket."
  value       = aws_s3_bucket.terraform_state.arn
}

output "state_bucket_region" {
  description = "AWS region of the Terraform remote state S3 bucket."
  value       = aws_s3_bucket.terraform_state.region
}

output "kms_key_arn" {
  description = "ARN of the optional KMS CMK for state encryption (null if using SSE-S3 AES256)."
  value       = var.enable_kms_cmk ? aws_kms_key.terraform_state[0].arn : null
}

output "state_access_policy_arn" {
  description = "ARN of the least-privilege IAM policy granting access to remote state and S3 lockfiles."
  value       = aws_iam_policy.terraform_state_access.arn
}

output "dev_backend_hcl_example" {
  description = "Ready-to-use backend configuration block for environments/dev using Terraform >= 1.10 native S3 lockfile."
  value = join("\n", compact([
    "bucket       = \"${aws_s3_bucket.terraform_state.id}\"",
    "key          = \"env/dev/terraform.tfstate\"",
    "region       = \"${var.aws_region}\"",
    "encrypt      = true",
    "use_lockfile = true",
    var.enable_kms_cmk ? "kms_key_id   = \"${aws_kms_key.terraform_state[0].arn}\"" : "",
  ]))
}

output "prod_backend_hcl_example" {
  description = "Ready-to-use backend configuration block for environments/prod using Terraform >= 1.10 native S3 lockfile."
  value = join("\n", compact([
    "bucket       = \"${aws_s3_bucket.terraform_state.id}\"",
    "key          = \"env/prod/terraform.tfstate\"",
    "region       = \"${var.aws_region}\"",
    "encrypt      = true",
    "use_lockfile = true",
    var.enable_kms_cmk ? "kms_key_id   = \"${aws_kms_key.terraform_state[0].arn}\"" : "",
  ]))
}

output "github_oidc_plan_role_arn" {
  description = "IAM Role ARN for GitHub Actions pull-request read-only Terraform plans (null if enable_github_oidc is false)."
  value       = var.enable_github_oidc ? aws_iam_role.github_plan[0].arn : null
}

output "github_oidc_deploy_role_arn" {
  description = "IAM Role ARN for GitHub Actions manually approved environment deployments (null if enable_github_oidc is false)."
  value       = var.enable_github_oidc ? aws_iam_role.github_deploy[0].arn : null
}
