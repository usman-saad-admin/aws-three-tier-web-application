# Step-by-Step Deployment Guide (Learner Cost-Safe Runbook)

> **CRITICAL SAFETY NOTICE:** Running `terraform apply` creates real AWS resources in `us-east-1` that charge hourly even when idle (~`$0.116/hr` for `dev`, or ~`$0.37` for a 3-hour testing session). Never assume AWS Free Tier eligibility. Always plan to run [cleanup-guide.md](cleanup-guide.md) right after validating and capturing screenshots.

---

## Step 0: Local Prerequisites & Billing Guardrail (Before Touching AWS)

1. Install required CLI tools on Windows PowerShell:
   ```powershell
   winget install Hashicorp.Terraform
   winget install Amazon.AWSCLI
   winget install Git.Git
   winget install Python.Python.3.12
   ```
   Restart PowerShell and confirm `terraform version` is `>= 1.10.0`.
2. In the **AWS Billing Console**, configure an **AWS Budget** alert (e.g., `$5.00` monthly forecasted email alert).
3. Configure an IAM Admin/Developer profile locally (`aws configure`) — **never** use root account access keys and **never** commit credentials.
4. Run offline local validation first (zero AWS cost):
   ```powershell
   cd C:\Users\Hp\.gemini\antigravity\scratch\aws-three-tier-web-application
   .\scripts\validate-local.ps1
   ```

---

## Step 1: Provision Terraform Remote State Bootstrap (One-Time, < $0.05/mo)

```powershell
cd C:\Users\Hp\.gemini\antigravity\scratch\aws-three-tier-web-application\terraform\bootstrap
Copy-Item terraform.tfvars.example terraform.tfvars
# Optional: Edit terraform.tfvars to set enable_github_oidc = true and github_repository = "<owner>/aws-three-tier-web-application"

terraform init
terraform plan -var-file="terraform.tfvars"
# Review plan carefully, then apply ONLY when ready:
terraform apply -var-file="terraform.tfvars"

# Export backend HCL block for dev:
terraform output -raw dev_backend_hcl_example
```

---

## Step 2: Provision the Development Three-Tier Stack (`dev`)

```powershell
cd C:\Users\Hp\.gemini\antigravity\scratch\aws-three-tier-web-application\terraform\environments\dev

Copy-Item terraform.tfvars.example terraform.tfvars
Copy-Item backend.hcl.example backend.hcl
# Paste the output of `terraform output -raw dev_backend_hcl_example` into backend.hcl

terraform init -backend-config=backend.hcl
terraform plan -var-file="terraform.tfvars"
# Review every resource and confirm dev cost settings (single_nat_gateway=true, rds_multi_az=false, t3.micro, db.t4g.micro)
terraform apply -var-file="terraform.tfvars"
```

*(Expect ~8–12 minutes for RDS PostgreSQL + CloudFront distribution provisioning.)*

---

## Step 3: Deploy the FastAPI Backend & Static Frontend

```powershell
cd C:\Users\Hp\.gemini\antigravity\scratch\aws-three-tier-web-application
.\scripts\deploy-application.ps1 -Environment dev -AwsRegion us-east-1
```

Wait ~2–3 minutes for Docker build on private EC2 (via SSM Run Command) and CloudFront invalidation, then open the HTTPS URL printed by `terraform output -raw application_url`.

---

## Step 4: Validate & Capture Portfolio Screenshots

1. Execute the live verification matrix in [testing-validation.md](testing-validation.md) (Sections 3.1–3.5).
2. Capture your AWS Console & application screenshots using [portfolio-showcase.md](portfolio-showcase.md).

---

## Step 5: Configure GitHub Actions OIDC (Optional CI/CD)

1. In GitHub Repository Settings → **Environments**, create `dev` and `prod` environments and add yourself as a **Required Reviewer** (mandatory approval before any deployment).
2. In GitHub Repository Settings → **Variables** (Actions Variables — *not* static access keys!), add:
   - `AWS_REGION` = `us-east-1`
   - `TF_STATE_BUCKET` = `<state_bucket_name output from bootstrap>`
   - `AWS_OIDC_PLAN_ROLE_ARN` = `<github_oidc_plan_role_arn output from bootstrap>`
   - `AWS_OIDC_DEPLOY_ROLE_ARN` = `<github_oidc_deploy_role_arn output from bootstrap>`
3. Zero `AWS_ACCESS_KEY_ID` or `AWS_SECRET_ACCESS_KEY` secrets are ever added to GitHub!

---

## Step 6: Mandatory Cleanup After Testing Session

Follow [cleanup-guide.md](cleanup-guide.md) and run `.\scripts\verify-cleanup.ps1` to confirm **zero** chargeable AWS resources remain!
