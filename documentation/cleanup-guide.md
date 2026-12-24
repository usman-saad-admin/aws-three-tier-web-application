# Complete Cleanup & Teardown Guide

**Project:** CloudTrack — Enterprise AWS Three-Tier Web Application
**Region:** `us-east-1`

> **Purpose:** Ensure you can cleanly destroy **100%** of provisioned AWS resources after testing so zero idle charges remain on your AWS bill.

---

## 1. Pre-Destroy Checklist

Before running `terraform destroy`, verify the following edge cases that commonly cause Terraform destroy failures on AWS:

1. **RDS Deletion Protection (`prod` only):**
   - In `dev`, `deletion_protection = false` and `skip_final_snapshot = true` are set so `terraform destroy` succeeds cleanly on the first pass.
   - In `prod`, you must first set `deletion_protection = false` and run `terraform apply` before `terraform destroy`.
2. **Versioned S3 Buckets (Static Assets & CloudTrail Audit Logs):**
   - In `dev`, Terraform configures `force_destroy = true` on workload buckets so `terraform destroy` automatically purges versioned objects.
   - If `force_destroy = false` (e.g., `prod`), you must empty all object versions and delete markers before destroying the bucket.
3. **CloudFront Distribution Timing:**
   - AWS requires CloudFront distributions to be disabled before deletion. Terraform handles this automatically, but expect **`terraform destroy` to take 10–20 minutes** overall (primarily waiting on CloudFront disable/delete and RDS termination).
4. **AWS Secrets Manager Recovery Window:**
   - By default, Secrets Manager retains deleted secrets for 7–30 days (`recovery_window_in_days`).
   - In `dev`, we configure `recovery_window_in_days = 0` so secrets delete immediately (allowing immediate re-deployment with the same secret name and avoiding lingering `$0.40/mo` charges).

---

## 2. Step-by-Step Workload Teardown (`dev` or `prod`)

### Step 1: Preview What Will Be Destroyed
Navigate to the environment directory (e.g., `terraform\environments\dev`) and run a destroy plan first:

```powershell
cd C:\Users\Hp\.gemini\antigravity\scratch\aws-three-tier-web-application\terraform\environments\dev
terraform plan -destroy -var-file="terraform.tfvars"
```

Review the output to verify every resource to be destroyed matches expectations.

### Step 2: Execute `terraform destroy`
> **Safety Rule:** Only execute this when you intentionally want to tear down the environment.

```powershell
terraform destroy -var-file="terraform.tfvars"
```

Type `yes` when prompted after inspecting the resource list.

**Expected Duration:** ~10–20 minutes (ALB + NAT Gateway detach ~2–4 min, RDS termination ~5–8 min, CloudFront disable & delete ~5–15 min).

---

## 3. Optional: Destroying the Bootstrap Stack (Remote State Bucket & GitHub OIDC)

Only perform this step when you are **completely finished** with the project and no longer need remote Terraform state or GitHub Actions OIDC:

1. Verify that both `environments/dev` and `environments/prod` have been completely destroyed (empty state files).
2. Empty all object versions from the Terraform remote state S3 bucket (because state buckets intentionally protect against accidental deletion).
3. Destroy the bootstrap stack:

```powershell
cd C:\Users\Hp\.gemini\antigravity\scratch\aws-three-tier-web-application\terraform\bootstrap
terraform destroy
```

---

## 4. Post-Destroy Verification Checklist (Prevent Surprise Bills!)

Always confirm **zero chargeable resources remain** in `us-east-1` via AWS CLI or AWS Console after teardown:

```powershell
# 1. Verify no active NAT Gateways (HIGHEST idle cost!)
aws ec2 describe-nat-gateways --region us-east-1 --filter "Name=state,Values=available,pending" --query "NatGateways[*].NatGatewayId"

# 2. Verify no unassociated Elastic IPs (billed at $0.005/hr!)
aws ec2 describe-addresses --region us-east-1 --query "Addresses[*].[AllocationId,PublicIp,AssociationId]"

# 3. Verify no running/stopped EC2 instances tagged for CloudTrack
aws ec2 describe-instances --region us-east-1 --filters "Name=tag:Project,Values=cloudtrack" "Name=instance-state-name,Values=pending,running,stopping,stopped" --query "Reservations[*].Instances[*].[InstanceId,State.Name]"

# 4. Verify no leftover EBS volumes
aws ec2 describe-volumes --region us-east-1 --filters "Name=tag:Project,Values=cloudtrack" --query "Volumes[*].[VolumeId,State,Size]"

# 5. Verify no Application Load Balancers remain
aws elbv2 describe-load-balancers --region us-east-1 --query "LoadBalancers[?contains(LoadBalancerName, 'cloudtrack')].LoadBalancerArn"

# 6. Verify no RDS instances or leftover manual snapshots remain
aws rds describe-db-instances --region us-east-1 --query "DBInstances[?contains(DBInstanceIdentifier, 'cloudtrack')].[DBInstanceIdentifier,DBInstanceStatus]"

# 7. Verify no CloudFront distributions remain
aws cloudfront list-distributions --query "DistributionList.Items[?contains(Comment, 'cloudtrack')].[Id,Status,Enabled]"

# 8. Verify no Secrets Manager secrets remain scheduled/active
aws secretsmanager list-secrets --region us-east-1 --query "SecretList[?contains(Name, 'cloudtrack')].[Name,DeletedDate]"
```

**Expected Output for All 8 Checks:** Empty arrays `[]`.

---

## 5. Troubleshooting Common Destroy Errors

| Error | Cause | Resolution |
| :--- | :--- | :--- |
| `BucketNotEmpty: The bucket you tried to delete is not empty` | Versioned objects or delete markers exist in an S3 bucket with `force_destroy = false`. | Empty all object versions and delete markers using AWS CLI `delete-objects`, then re-run `terraform destroy`. |
| `DependencyViolation: Network interface is currently in use` | ALB or NAT Gateway ENIs take 30–60 seconds to fully detach in AWS before subnets/VPC can delete. | Wait 60 seconds and re-run `terraform destroy` (idempotent). |
| `InvalidParameterCombination: Cannot delete protected DB Instance` | RDS `deletion_protection = true` is active (`prod`). | Set `deletion_protection = false`, run `terraform apply`, then run `terraform destroy`. |
| `InvalidRequestException: You can't create this secret because a secret with this name is already scheduled for deletion` | Previous secret had a non-zero recovery window. | Run `aws secretsmanager delete-secret --secret-id <name> --force-delete-without-recovery --region us-east-1`. |
| `Error acquiring the state lock` | A previous Terraform run was interrupted and left a `.tflock` object in S3. | Verify no CI job or teammate is running Terraform, then run `terraform force-unlock <LOCK_ID>`. |
