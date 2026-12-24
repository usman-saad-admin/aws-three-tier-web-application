# Testing & Validation Procedures

**Project:** CloudTrack — Enterprise AWS Three-Tier Web Application
**Note:** Distinguish clearly between **offline static/unit validation** (zero AWS cost) and **live AWS post-deployment verification** (run only after explicitly approving deployment in Phase 8).

---

## 1. Offline Terraform Validation (Zero AWS Cost)

Run `.\scripts\validate-local.ps1` from the repository root, or execute manually:

| Test ID | Procedure | Expected Result |
| :--- | :--- | :--- |
| **TF-01** | `terraform fmt -check -recursive -diff terraform/` | Exit code `0`, empty output (all HCL canonically formatted). |
| **TF-02** | `terraform init -backend=false` & `terraform validate` across `bootstrap`, all 7 modules, `dev`, and `prod` | `Success! The configuration is valid.` on all 10 directories. |
| **TF-03** | `tflint --init` && `tflint --recursive --chdir=terraform` | Exit code `0`, zero AWS ruleset errors or unused declarations. |
| **TF-04** | `trivy config --severity CRITICAL,HIGH terraform/` | Zero CRITICAL/HIGH IaC security findings. |

---

## 2. Offline Application Unit Tests (Zero AWS Cost)

| Test ID | Procedure | Expected Result |
| :--- | :--- | :--- |
| **APP-01** | `cd application\backend; pytest -v` | All 5 tests pass (`test_liveness_health_endpoint`, `test_database_readiness_connected`, `test_database_readiness_returns_503_on_outage`, `test_full_crud_and_summary_lifecycle`, `test_validation_rejects_invalid_payload`). |
| **APP-02** | `docker build -t cloudtrack-api:local application\backend` | Non-root Docker image builds cleanly; `docker run --rm cloudtrack-api:local id` prints `uid=... (cloudtrack)` (non-root). |
| **APP-03** | `cd application; docker compose up --build` → open `http://localhost:8080` | Both `API: Healthy (local)` and `RDS PostgreSQL: Connected` badges turn green; create/update/delete persists across browser refresh. |

---

## 3. Live AWS Post-Deployment Validation (Run Only After Explicit `terraform apply`)

Let `$CF_URL = (terraform output -raw application_url)` and `$ALB_DNS = (terraform output -raw alb_dns_name)`.

### 3.1 Application Availability & Load Balancer Health Checks
| Test ID | Command / Action | Expected Result |
| :--- | :--- | :--- |
| **LIVE-01** | `curl.exe -I "$CF_URL/"` | HTTP `200 OK`, `x-cache: Hit from cloudfront` (on 2nd request), security headers (`strict-transport-security`, `x-content-type-options`) present. |
| **LIVE-02** | `curl.exe -s "$CF_URL/api/health"` | HTTP `200 OK` JSON: `{"status":"healthy","service":"cloudtrack-api","environment":"dev",...}`. |
| **LIVE-03** | `aws elbv2 describe-target-health --target-group-arn <TG_ARN> --region us-east-1` | All registered private EC2 instances report `State: "healthy"`. |

### 3.2 Database Connectivity & TLS Verification
| Test ID | Command / Action | Expected Result |
| :--- | :--- | :--- |
| **DB-01** | `curl.exe -s "$CF_URL/api/health/db"` | HTTP `200 OK` JSON with `"status": "connected"` and `"ssl_in_use": true` (confirming `rds.force_ssl = 1` TLS enforcement). |
| **DB-02** | Create a record via CloudTrack UI → reload page → update status → delete | Record persists in Amazon RDS PostgreSQL across requests and refreshes. |
| **DB-03** | `aws rds describe-db-instances --db-instance-identifier cloudtrack-dev-postgres --query "DBInstances[0].PubliclyAccessible"` | Returns `false`. |

### 3.3 Security Group Restrictions, OAC, Origin Verification & IMDSv2
| Test ID | Command / Action | Expected Result |
| :--- | :--- | :--- |
| **SEC-01** | `curl.exe -I "https://<static-bucket>.s3.us-east-1.amazonaws.com/index.html"` | HTTP **`403 Forbidden`** (Block Public Access + OAC-only policy blocks direct S3 downloads). |
| **SEC-02** | `curl.exe -i "http://$ALB_DNS/api/health"` (bypassing CloudFront) | Connection **times out** (when `restrict_alb_to_cloudfront = true`) OR returns HTTP **`403 Forbidden`** (`"Direct ALB access is blocked"`) if SG allows your IP without `X-Origin-Verify`. |
| **SEC-03** | Start SSM session (`aws ssm start-session --target <instance-id>`) and run `curl -i http://169.254.169.254/latest/meta-data/` | HTTP **`401 Unauthorized`** (proving IMDSv1 is disabled and IMDSv2 is enforced). |
| **SEC-04** | Verify EC2 has no public IP: `aws ec2 describe-instances --instance-ids <id> --query "Reservations[0].Instances[0].PublicIpAddress"` | Returns `null`. |
| **SEC-05** | Attempt TCP connection to RDS endpoint from local workstation (`Test-NetConnection <rds-host> -Port 5432`) | `TcpTestSucceeded : False` (isolated DB subnet + `sg-db` blocks external access). |

### 3.4 IAM Least Privilege & CloudWatch / CloudTrail Monitoring
| Test ID | Command / Action | Expected Result |
| :--- | :--- | :--- |
| **IAM-01** | Inside SSM session, run `aws s3 ls` or attempt to read another secret | `AccessDenied` — EC2 role can read ONLY its exact RDS secret ARN, `/artifacts/*` prefix, and app log group. |
| **MON-01** | `aws logs tail /cloudtrack/dev/app --since 10m --region us-east-1` | Structured JSON FastAPI logs appear in real time. |
| **MON-02** | `aws cloudwatch describe-alarms --alarm-name-prefix cloudtrack-dev --query "MetricAlarms[*].[AlarmName,StateValue]"` | All 6 alarms exist and report `OK`. |
| **MON-03** | `aws s3 ls s3://<cloudtrail-audit-bucket>/AWSLogs/ --recursive` | Encrypted `.json.gz` CloudTrail management event logs present. |

### 3.5 Resilience & Failure Scenarios
| Test ID | Failure Simulation | Expected Result |
| :--- | :--- | :--- |
| **FAIL-01** | Inside SSM session, run `sudo docker kill cloudtrack-api` | Docker `--restart unless-stopped` restarts container within ~5 seconds; `/api/health` recovers automatically. |
| **FAIL-02** | Terminate an EC2 instance (`aws ec2 terminate-instances --instance-ids <id>`) | ALB detects unhealthy target, `alb-unhealthy-hosts` alarm fires (if single instance), and ASG automatically launches and registers a replacement instance in a private subnet within ~3–5 minutes. |
| **FAIL-03** | *(Prod Multi-AZ only)* Trigger RDS failover (`aws rds reboot-db-instance --force-failover`) | Standby replica promotes automatically in ~60–120 seconds; `/api/health/db` returns `503` briefly during DNS switchover and recovers automatically with zero data loss. |
