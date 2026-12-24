# CloudTrack Monitoring & Troubleshooting Runbook

## 1. Quick Diagnostic Commands (Zero SSH — Uses SSM & AWS CLI)

```powershell
# List private EC2 instances in the dev ASG
aws ec2 describe-instances --region us-east-1 `
  --filters "Name=tag:Project,Values=cloudtrack" "Name=tag:Environment,Values=dev" "Name=instance-state-name,Values=running" `
  --query "Reservations[*].Instances[*].[InstanceId,PrivateIpAddress,Placement.AvailabilityZone]" --output table

# Open interactive shell on a private EC2 instance via SSM Session Manager
aws ssm start-session --target <INSTANCE_ID> --region us-east-1

# Tail live FastAPI container logs from CloudWatch Logs
aws logs tail /cloudtrack/dev/app --follow --region us-east-1

# Inspect VPC Flow Logs (rejected network flows in dev)
aws logs tail /aws/vpc/cloudtrack-dev/flow-logs --since 15m --region us-east-1
```

---

## 2. Common Failure Modes & Step-by-Step Resolution

### Issue A: CloudFront Returns `502 Bad Gateway` or `504 Gateway Timeout` on `/api/*`
1. **Check ALB Target Health:**
   ```powershell
   aws elbv2 describe-target-health --target-group-arn <TG_ARN> --region us-east-1
   ```
2. **If Targets Are `unhealthy`:** Connect via SSM and inspect bootstrap + Docker logs:
   ```bash
   sudo cat /var/log/cloudtrack-bootstrap.log
   sudo docker ps -a
   sudo docker logs --tail 100 cloudtrack-api
   curl -i http://127.0.0.1:8000/api/health
   ```
3. **If Targets Are `healthy` but CloudFront Still Returns `502`/`504`:**
   - Verify `alb_origin_protocol_policy` in `storage-cdn` matches the active ALB listener (`http-only` in dev without ACM, `https-only` in prod with ACM).
   - Verify `sg-alb` permits the CloudFront managed prefix list on that exact port (`80` or `443`).

### Issue B: CloudFront Returns `403 Forbidden` on `/api/*`
- **Root Cause:** ALB `X-Origin-Verify` listener rule did not receive a matching header value from CloudFront.
- **Fix:** Verify `terraform plan` shows no drift between `module.alb` and `module.storage_cdn` (`random_password.origin_verify[0].result`).

### Issue C: `/api/health` Returns `200`, but `/api/health/db` Returns `503 Service Unavailable`
1. **Check Container Logs (`aws logs tail /cloudtrack/dev/app`):**
   - `Unable to load database credentials from AWS Secrets Manager` → Verify EC2 IAM Role has `secretsmanager:GetSecretValue` for `module.rds.db_master_user_secret_arn` and private subnet has outbound HTTPS 443 via NAT Gateway.
   - `connection timeout` on port `5432` → Verify `sg-app` egress allows `5432` → `sg-db` and `sg-db` ingress allows `5432` ← `sg-app`.
   - `no pg_hba.conf entry ... no encryption` → Verify `DB_SSLMODE=require` is set (RDS enforces `rds.force_ssl = 1`).

### Issue D: EC2 Instance Does Not Appear in SSM Session Manager
- **Checklist:**
  1. Confirm `enable_nat_gateway = true` in `terraform.tfvars` (private EC2 requires NAT Gateway or 3 SSM Interface VPC Endpoints to reach `ssm`, `ssmmessages`, `ec2messages`).
  2. Confirm `sg-app` allows outbound TCP `443` (`app_https_egress`).
  3. Confirm Launch Template attaches `app_instance_profile_name` containing `AmazonSSMManagedInstanceCore`.

### Issue E: Frontend Changes Not Visible After `aws s3 sync`
- **Root Cause:** CloudFront caches static S3 objects (`Managed-CachingOptimized`).
- **Fix:** Create a CloudFront invalidation:
  ```powershell
  aws cloudfront create-invalidation --distribution-id <CF_DIST_ID> --paths "/*"
  ```

### Issue F: Terraform Fails With `Error acquiring the state lock`
- **Root Cause:** An interrupted CI or local Terraform run left behind a `.tflock` object in the S3 remote state bucket (`use_lockfile = true`).
- **Fix:** Confirm no other Terraform job is actively running, copy the Lock ID from the error output, and run:
  ```powershell
  terraform force-unlock <LOCK_ID>
  ```
