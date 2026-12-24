# Automation & Operations Scripts

| Script | Purpose | Modifies AWS? |
| :--- | :--- | :---: |
| [`validate-local.ps1`](validate-local.ps1) | Runs offline `terraform fmt -check`, `terraform init -backend=false`, `terraform validate` across bootstrap, all 7 modules, `dev`, and `prod`, plus FastAPI `pytest`. | **No** (Zero cost) |
| [`deploy-application.ps1`](deploy-application.ps1) | Packages FastAPI backend into `cloudtrack-backend.tar.gz`, uploads to private S3 artifacts bucket, triggers keyless container deployment via AWS SSM Run Command, syncs frontend to private S3 static bucket, and invalidates CloudFront cache. | Yes (App deploy after Terraform apply) |
| [`verify-cleanup.ps1`](verify-cleanup.ps1) | Runs 8 read-only AWS CLI checks after `terraform destroy` to confirm zero chargeable NAT Gateways, EIPs, EC2s, EBS volumes, ALBs, RDS instances, CloudFront distributions, or Secrets remain. | **No** (Read-only audit) |
