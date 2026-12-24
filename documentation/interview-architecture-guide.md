# Solutions Architect Interview Guide — CloudTrack Architecture Decisions

Use this reference to confidently explain *why* each engineering trade-off in **CloudTrack** was chosen during AWS Solutions Architect, Cloud Engineer, or DevOps interviews.

---

### 1. Why three subnet tiers (Public / Private App / Private DB) instead of two?
Separating Application and Database tiers into distinct private subnets allows independent Route Tables (`private_app` routes outbound via NAT + S3 Gateway Endpoint; `private_db` has **zero** outbound internet route) and clean blast-radius isolation. Even if an application route table were misconfigured, the database tier remains isolated.

### 2. Why CloudFront Multi-Origin (`/*` → S3 OAC, `/api/*` → ALB)?
- **Zero-cost HTTPS in dev:** CloudFront provides TLS 1.2+ on `*.cloudfront.net` without buying a custom domain.
- **Zero CORS complexity:** Static UI and `/api/*` share the same origin.
- **Compute offload:** Static HTML/CSS/JS is served directly from CloudFront edge PoPs—reducing EC2/ALB load and cost.
- **Defense against ALB bypass:** We pair AWS's managed CloudFront origin-facing prefix list on `sg-alb` with a high-entropy `X-Origin-Verify` header checked by an ALB listener rule (`403 Forbidden` default action), blocking both direct internet scanners and unauthorized third-party CloudFront distributions.

### 3. Why did you only enable ONE ALB ingress port when `restrict_alb_to_cloudfront = true`?
AWS's managed prefix list `com.amazonaws.global.cloudfront.origin-facing` carries a **55-rule weight** against the default **60-rule inbound quota** per VPC Security Group. Attaching it to both port 80 and port 443 consumes `110 > 60` rules and fails at apply time (`RulesPerSecurityGroupLimitExceeded`). Because CloudFront only ever speaks one origin protocol (`http-only` in dev without ACM, or `https-only` in prod with ACM), opening only the active origin port keeps rule weight at `55 <= 60`—and we enforced that invariant with a Terraform `lifecycle { precondition {} }`.

### 4. Why use a NAT Gateway in `dev` instead of replacing it with Interface VPC Endpoints?
Supporting private EC2 with SSM Session Manager (3 endpoints), Secrets Manager (1), and CloudWatch Logs (1) requires **5 Interface VPC Endpoints**. At ~\$7.20/month/AZ each, 5 endpoints cost **~\$36/mo (1 AZ)** or **~\$72/mo (2 AZs)**—matching or exceeding a NAT Gateway—and still cannot pull Amazon Linux 2023 `dnf` patches or public Docker images. We always attach the **\$0/hr S3 Gateway Endpoint** to eliminate NAT data charges for S3, use 1 NAT GW in `dev` (~\$0.15 for a 3-hour lab), and 2 NAT GWs in `prod` for AZ resilience.

### 5. Why use AWS Systems Manager Session Manager instead of a Bastion Host?
A Bastion host adds another EC2 instance to pay for, patch, and secure, plus SSH port `22` exposure and `.pem` key distribution risk. SSM Session Manager uses an outbound TLS 443 agent channel + IAM (`AmazonSSMManagedInstanceCore`) with zero open inbound ports and full CloudTrail session auditing.

### 6. Why separate `static_assets` and `app_artifacts` into two S3 buckets?
Because `static_assets` is served publicly through CloudFront OAC. Storing backend deployment bundles (`cloudtrack-backend.tar.gz`) in a **separate** non-CDN private bucket ensures backend code can never be downloaded via CloudFront, while private EC2 instances pull bundles over the free S3 Gateway Endpoint.

### 7. Why `manage_master_user_password = true` on Amazon RDS?
Generating a password via `random_password` writes the plaintext database password into `terraform.tfstate`. Using RDS native Secrets Manager integration (`manage_master_user_password = true`) keeps the master password 100% inside AWS Secrets Manager—it **never enters Git or Terraform state**—and FastAPI retrieves it at runtime via `boto3` + EC2 IAM Role.

### 8. Why Terraform `>= 1.10` Native S3 State Locking (`use_lockfile = true`)?
Historically, Terraform S3 remote state required provisioning and maintaining an extra DynamoDB table just for state locking. Terraform 1.10 introduced native S3 conditional-write lockfiles (`*.tflock`), simplifying architecture and eliminating DynamoDB while preserving concurrency safety. We also added `expiration { expired_object_delete_marker = true }` to the S3 lifecycle policy so repeated `.tflock` delete markers on the versioned bucket never accumulate.

### 9. Why `http_put_response_hop_limit = 2` on EC2 Launch Template IMDSv2?
IMDSv2 blocks SSRF credential theft by requiring a `PUT` token request. However, Docker containers run inside a virtual bridge network (`docker0`), adding one extra network hop compared to host processes. Setting `http_tokens = "required"` with `http_put_response_hop_limit = 2` keeps IMDSv1 disabled while allowing the containerized FastAPI `boto3` client to safely obtain temporary IAM role credentials.

### 10. How did you avoid Terraform circular dependencies across Security, RDS, Compute, and Monitoring?
- Between Security Groups: Created empty SG shells first (`create_before_destroy` + `name_prefix`) and attached standalone `aws_vpc_security_group_ingress_rule` / `egress_rule` resources.
- Between IAM & Target Resources: Kept base SSM role creation in `module "security"`, owned the app CloudWatch Log Group inside `module "compute"`, and attached exact least-privilege runtime permissions (`app_runtime_least_privilege`) in the environment root *after* RDS, Storage/CDN, and Compute outputs exist—creating a strictly acyclic DAG with zero wildcard ARNs.
