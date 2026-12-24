# Terraform Bootstrap & Remote State Architecture

This directory contains the one-time **Bootstrap Stack** (`terraform/bootstrap/`) that provisions secure, production-grade Terraform remote state infrastructure in `us-east-1`.

## Why Bootstrap Runs First (The Chicken-and-Egg Pattern)

Terraform cannot store its state inside an S3 bucket that does not exist yet. In enterprise AWS environments, a small, dedicated **bootstrap configuration** creates the remote state S3 bucket using local state once, and then all workload environments (`environments/dev`, `environments/prod`) reference that S3 bucket using **Terraform `>= 1.10` native S3 state locking (`use_lockfile = true`)**.

## What `terraform/bootstrap/` Provisions

| Resource | Purpose |
| :--- | :--- |
| `aws_s3_bucket.terraform_state` | Globally unique S3 bucket (`<project>-tfstate-<account-id>-<region>`) storing `.tfstate` and `.tflock` files. |
| `aws_s3_bucket_ownership_controls` | Sets `BucketOwnerEnforced` to disable legacy S3 ACLs. |
| `aws_s3_bucket_public_access_block` | Blocks 100% of public ACLs and public bucket policies. |
| `aws_s3_bucket_versioning` | Enables versioning so corrupted or accidentally overwritten state files can be recovered. |
| `aws_s3_bucket_server_side_encryption_configuration` | Enforces encryption at rest (`AES256` by default for `$0` key cost, or optional KMS CMK via `enable_kms_cmk = true`). |
| `aws_s3_bucket_lifecycle_configuration` | Aborts incomplete multipart uploads after 7 days and expires aged noncurrent versions (keeping 10 latest rollback versions). |
| `aws_s3_bucket_policy` | Denies non-HTTPS requests (`aws:SecureTransport == false`), rejects TLS `< 1.2`, and blocks SSE downgrade headers. |
| `aws_iam_policy.terraform_state_access` | Least-privilege IAM policy scoped to `env/*` with `GetObject`, `PutObject`, and `DeleteObject` (required for `.tflock` lock release). |

## Native S3 State Locking (`use_lockfile = true`)

Starting in **Terraform 1.10**, the S3 backend supports native state locking using S3 conditional writes (`If-None-Match`). When you run `terraform plan` or `terraform apply`:
1. Terraform writes a `<key>.tflock` object conditionally in S3.
2. Any concurrent run fails safely instead of corrupting state.
3. Terraform deletes `<key>.tflock` when the operation completes.

This eliminates the legacy DynamoDB lock table while maintaining full concurrency safety.

## Safe Usage (Validate Locally Before Ever Applying)

```powershell
cd terraform\bootstrap
Copy-Item terraform.tfvars.example terraform.tfvars
terraform fmt -check -recursive
terraform init
terraform validate
terraform plan -var-file="terraform.tfvars"
```

> **Cost Note:** With `enable_kms_cmk = false`, this bootstrap stack costs **< $0.05/month** (pennies of S3 storage and API requests). Enabling `enable_kms_cmk = true` adds **$1.00/month** for the dedicated KMS Customer Managed Key.
