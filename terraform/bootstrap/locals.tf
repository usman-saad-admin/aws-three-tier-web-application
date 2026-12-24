locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition

  name_prefix = "${var.project_name}-bootstrap"

  # Globally unique S3 bucket name scoped to project, AWS account ID, and region
  state_bucket_name = "${var.project_name}-${var.state_bucket_prefix}-${local.account_id}-${var.aws_region}"

  # Selected encryption algorithm based on cost/security toggle
  sse_algorithm = var.enable_kms_cmk ? "aws:kms" : "AES256"

  common_tags = merge(
    {
      Project     = var.project_name
      Environment = "shared"
      Component   = "terraform-bootstrap"
      ManagedBy   = "terraform"
      Owner       = var.owner
    },
    var.additional_tags
  )
}
