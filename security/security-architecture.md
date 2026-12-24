# Security Architecture & Controls Specification

**Project:** CloudTrack — Enterprise AWS Three-Tier Web Application
**Security Framework Alignment:** AWS Well-Architected Security Pillar, CIS AWS Foundations Benchmark, OWASP Top 10
**Status:** Updated for Phase 3.3 — Tiered Security Groups, EC2 SSM IAM Role & Optional KMS CMK implemented in `terraform/modules/security/` *(GitHub OIDC roles and live penetration/policy checks follow in Phases 5–7)*

---

## 1. Security Principles & Defense-in-Depth

This architecture applies **seven concentric layers of defense** so that no single misconfiguration leads to full compromise:

1. **Edge & Origin Protection:** CloudFront TLS termination, S3 Origin Access Control (OAC), CloudFront prefix list filtering, and ALB `X-Origin-Verify` header enforcement.
2. **Network Segmentation:** Custom 3-tier VPC (`Public` / `Private App` / `Private DB`), zero public IPs on compute/DB, Security Group chaining, isolated DB route table.
3. **Compute Hardening:** Amazon Linux 2023, Docker non-root container user, **IMDSv2 mandatory**, encrypted EBS volumes, zero SSH port 22, **SSM Session Manager** access only.
4. **Identity & Least Privilege:** Scoped EC2 IAM Instance Profile, keyless GitHub Actions **IAM OIDC federation** locked to repo/branch/environment.
5. **Secrets & Cryptography:** Runtime secret retrieval from **AWS Secrets Manager** (zero hardcoded credentials), encryption at rest (KMS/AES256) and in transit (TLS 1.2+).
6. **IaC & State Integrity:** Encrypted, versioned S3 Terraform state with **native S3 lockfile** (`use_lockfile = true`), automated static security scanning (`trivy`/`checkov`) in CI.
7. **Detection & Auditability:** AWS CloudTrail API audit logging, CloudWatch structured logs & anomaly alarms.

---

## 2. Network Security & Security Group Matrix (Implemented in `terraform/modules/security/`)

Security Groups enforce **stateful, SG-to-SG least privilege** using standalone `aws_vpc_security_group_ingress_rule` and `aws_vpc_security_group_egress_rule` resources (eliminating inline circular-dependency deadlocks):

| Security Group | Direction | Protocol / Port | Source / Destination | Justification |
| :--- | :--- | :--- | :--- | :--- |
| **`sg-alb`** | Inbound | `prod`: TCP `443` only<br>`dev`: TCP `80` / `443` | `prod`: AWS Managed Prefix List `com.amazonaws.global.cloudfront.origin-facing` (weight 55/60 rules)<br>`dev`: Configurable `alb_ingress_cidrs` | Public/edge entry terminates strictly at the ALB. Prod enables only the single CloudFront origin port (`443`) to stay within the AWS default 60-rule SG quota (`55 <= 60`). |
| **`sg-alb`** | Outbound | TCP `8000` (`var.app_port`) | **`sg-app`** | Forwards validated API requests and `/api/health` checks exclusively to private application instances. No `0.0.0.0/0` egress. |
| **`sg-app`** | Inbound | TCP `8000` (`var.app_port`) | **`sg-alb`** | Accepts traffic **only** from the ALB—zero `0.0.0.0/0` ingress and zero SSH (`22`) ingress. |
| **`sg-app`** | Outbound | TCP `5432` (`var.db_port`) | **`sg-db`** | PostgreSQL database queries over TLS strictly to the Database SG. |
| **`sg-app`** | Outbound | TCP `443` | `0.0.0.0/0` *(via NAT GW / Free S3 Gateway VPCE)* | Outbound TLS 443 for SSM Session Manager Agent, AWS Secrets Manager, CloudWatch Logs, Amazon S3, and Amazon Linux 2023/Docker HTTPS pulls. |
| **`sg-app`** | Outbound | UDP `53` & TCP `53` | `${cidrhost(var.vpc_cidr, 2)}/32` (`10.0.0.2/32`) | Explicit least-privilege DNS egress intent to the VPC Resolver IP. *(Note: AWS AmazonProvidedDNS at `.2` / `169.254.169.253` is handled at the EC2 hypervisor layer and not blocked by SGs; this rule ensures explicit auditability and compatibility if a custom in-VPC resolver is ever used.)* |
| **`sg-db`** | Inbound | TCP `5432` (`var.db_port`) | **`sg-app`** | Restricts PostgreSQL strictly to Application Tier instances; zero public/CIDR ingress. |
| **`sg-db`** | Outbound | **None** | — | AWS Security Groups are stateful; return traffic to `sg-app` is allowed automatically while blocking any DB-initiated outbound connections. |

### 2.1 Security Group Dependency Architecture (Why Standalone Rule Resources Matter)

Inline `ingress` / `egress` blocks inside `aws_security_group` create a circular dependency whenever two Security Groups reference each other (`sg-alb` egress → `sg-app`, and `sg-app` ingress ← `sg-alb`). Our Terraform module solves this cleanly:

```text
module.networking.vpc_id
   ├── aws_security_group.alb  (shell SG, create_before_destroy)
   ├── aws_security_group.app  (shell SG, create_before_destroy)
   └── aws_security_group.db   (shell SG, create_before_destroy)
          │
          ├── aws_vpc_security_group_egress_rule.alb_to_app   (alb -> app:8000)
          ├── aws_vpc_security_group_ingress_rule.app_from_alb (app <- alb:8000)
          ├── aws_vpc_security_group_egress_rule.app_to_db    (app -> db:5432)
          └── aws_vpc_security_group_ingress_rule.db_from_app  (db <- app:5432)
```

All three empty shell Security Groups are created first with `revoke_rules_on_delete = true`, followed by standalone ingress/egress rules referencing each other cleanly—guaranteeing deterministic `terraform apply` and clean `terraform destroy`.

---

## 3. CloudFront-to-ALB Origin Security & HTTPS Posture

### 3.1 Preventing Direct ALB Bypass

Even when an ALB sits in public subnets (required for internet-facing CloudFront origin connectivity), attackers should not bypass CloudFront directly:
- **Layer 1 (Network):** `sg-alb` restricts inbound connections to the AWS-managed prefix list `com.amazonaws.global.cloudfront.origin-facing`.
- **Layer 2 (Header Verification):** CloudFront injects a randomly generated secret header `X-Origin-Verify` on every origin request. The ALB Listener's default action returns **`403 Forbidden`**, and only a higher-priority rule matching the exact `X-Origin-Verify` header forwards requests to the FastAPI Target Group.
- **Secret Hygiene:** The `X-Origin-Verify` value is generated via Terraform `random_password` marked `sensitive = true` (never hardcoded in Git).

### 3.2 Encryption in Transit (Dev vs. Prod Transparency)

| Hop | Development (No Custom Domain) | Production (Custom Domain + ACM) |
| :--- | :--- | :--- |
| **User Browser ↔ CloudFront** | **HTTPS (TLS 1.2+)** via default `*.cloudfront.net` cert (`redirect-to-https`) | **HTTPS (TLS 1.2+)** via custom ACM cert in `us-east-1` (`redirect-to-https`) |
| **CloudFront ↔ S3 Static Bucket** | **HTTPS (TLS 1.2+)** signed via Origin Access Control (SigV4) | **HTTPS (TLS 1.2+)** signed via Origin Access Control (SigV4) |
| **CloudFront ↔ ALB** | **HTTP (80)** over AWS private edge-to-region backbone *(ACM cannot issue public certs for `*.elb.amazonaws.com`)* + `X-Origin-Verify` | **HTTPS (443)** (`origin_protocol_policy = "https-only"`) using ACM cert on ALB + `ELBSecurityPolicy-TLS13-1-2-2021-06` + `X-Origin-Verify` |
| **EC2 FastAPI ↔ RDS PostgreSQL** | **TLS (`sslmode=require`)** using RDS CA bundle (`rds.force_ssl = 1`) | **TLS (`sslmode=verify-full`)** using RDS CA bundle (`rds.force_ssl = 1`) |

---

## 4. Identity & Access Management (IAM)

### 4.1 EC2 Instance Profile (Least Privilege)
EC2 instances receive an IAM Role with **only** the minimum required permissions:
- `AmazonSSMManagedInstanceCore` — Enables keyless SSM Session Manager access and patch compliance.
- **Scoped Secrets Manager Policy:** `secretsmanager:GetSecretValue` and `secretsmanager:DescribeSecret` restricted to the **exact ARN** of this environment's RDS secret (never `*`).
- **Scoped KMS Policy:** `kms:Decrypt` only (least privilege—no `kms:GenerateDataKey` on EC2) restricted to the specific application KMS CMK ARN (`alias/cloudtrack-<env>-app`) when `enable_kms_cmk = true`. *(Separate from the shared Phase 3.1 bootstrap state KMS CMK `alias/cloudtrack-terraform-state`, preserving cryptographic isolation between Terraform state and workload data; includes the `logs.<region>.amazonaws.com` service principal policy required for CloudWatch Logs encryption.)*
- **Scoped CloudWatch Logs Policy:** `logs:CreateLogStream`, `logs:PutLogEvents`, `logs:DescribeLogStreams` restricted to `/cloudtrack/<env>/*`.
- **Scoped S3 Read Policy:** `s3:GetObject` restricted solely to the application artifact prefix (if bootstrapping app bundle from S3).

### 4.2 GitHub Actions IAM OIDC Federation (Zero Static Access Keys)
Long-lived `AWS_ACCESS_KEY_ID` and `AWS_SECRET_ACCESS_KEY` secrets are **prohibited**:
- Configure an **AWS IAM OIDC Identity Provider** for `https://token.actions.githubusercontent.com` (audience `sts.amazonaws.com`).
- Create scoped IAM Roles for GitHub Actions:
  - **PR Plan Role (Read-Only + State Lock):** Bound to `repo:<org>/aws-three-tier-web-application:pull_request` — can run `terraform plan` and acquire/release the S3 state lockfile, **cannot** create/modify/destroy AWS infrastructure.
  - **Deploy Role (Environment-Scoped):** Bound strictly to `repo:<org>/aws-three-tier-web-application:environment:dev` or `environment:prod` — only assumable after GitHub Environment Required Reviewers approve the run.

---

## 5. Secrets Management & Encryption at Rest

| Asset | Storage Mechanism | Encryption Method | Rotation / Lifecycle |
| :--- | :--- | :--- | :--- |
| **RDS Master Credentials** | AWS Secrets Manager | KMS (`alias/aws/secretsmanager` or CMK) | Auto-generated; rotation-ready |
| **RDS Database Volumes & Snapshots** | Amazon RDS (`gp3`) | KMS (`storage_encrypted = true`) | Automated backups encrypted |
| **EC2 Root Volumes** | Amazon EBS (`gp3`) | KMS (`encrypted = true` in Launch Template) | Deleted on instance termination |
| **Static Assets S3 Bucket** | Amazon S3 | SSE-S3 / SSE-KMS + Block Public Access | Versioned; TLS-only bucket policy |
| **CloudTrail Audit Bucket** | Amazon S3 | SSE-KMS + Block Public Access | Lifecycle expiration (90d dev / 365d prod) |
| **Terraform Remote State Bucket** | Amazon S3 | SSE-S3 / SSE-KMS + Block Public Access + Native S3 Lockfile | Versioned; TLS-only bucket policy; prevent destroy |
| **Application & System Logs** | CloudWatch Logs | AWS-managed / KMS encryption | Explicit retention (7d dev / 30d prod) |

---

## 6. Terraform Remote State Security Architecture

Terraform state files contain sensitive resource metadata and must be protected as Tier-0 security assets:
- **No Local State Commits:** `.gitignore` blocks `*.tfstate`, `*.tfstate.*`, `*.tflock`, and `*.tfvars` (allowing only `*.tfvars.example`).
- **S3 Native Lockfile (`use_lockfile = true`):** Uses S3 conditional writes (`If-None-Match`) introduced in Terraform 1.10+ to prevent concurrent state corruption with zero DynamoDB overhead.
- **Hardened S3 Bucket Policy:**
  - Enforces `aws:SecureTransport = true` (rejects unencrypted HTTP).
  - Denies unencrypted uploads (`s3:x-amz-server-side-encryption`).
  - Blocks all public ACLs and public bucket policies.
- **State Isolation:** `dev` and `prod` write to distinct object keys (`env/dev/terraform.tfstate`, `env/prod/terraform.tfstate`) with separate IAM role scopes.

---

## 7. Private EC2 Security & How SSM Session Manager Replaces Public SSH

- **Zero SSH / Zero Bastion:** Port `22` is never opened in any Security Group, no EC2 SSH key pairs (`.pem`) are needed, and no Bastion EC2 host needs to be paid for or patched.
- **How SSM Session Manager Works:**
  1. Amazon Linux 2023 ships with the AWS SSM Agent pre-installed.
  2. The EC2 instance assumes `aws_iam_role.app_ec2` (via `aws_iam_instance_profile.app_ec2`) with the AWS-managed policy `AmazonSSMManagedInstanceCore`.
  3. Using **outbound TCP 443** (permitted by `aws_vpc_security_group_egress_rule.app_https_egress`) through the NAT Gateway (or PrivateLink SSM endpoints), the SSM Agent establishes an encrypted, outbound control channel to the AWS Systems Manager control plane.
  4. Authorized engineers initiate shells via `aws ssm start-session --target <instance-id>` authenticated strictly by IAM and audited in CloudTrail—with **zero inbound ports** open on the EC2 instance.
- **IMDSv2 Enforcement:** `http_tokens = "required"` and `http_put_response_hop_limit = 2` (hop limit `2` allows Docker containers inside EC2 to safely fetch IAM credentials via IMDSv2 without exposing IMDSv1).
- **Container Hardening:** The FastAPI Dockerfile runs as an unprivileged non-root Linux user with read-only filesystem practices where applicable and pinned dependencies.

---

## 8. Audit Logging, Monitoring & CI Security Gates

- **AWS CloudTrail:** Captures all account management events across regions into the encrypted Audit S3 bucket with log file integrity validation (`enable_log_file_validation = true`).
- **Automated Shift-Left CI Checks (Phase 6):**
  - `trivy config` and/or `checkov` scans all Terraform modules for misconfigurations (open SGs, unencrypted volumes, missing IMDSv2, overly permissive IAM).
  - `tflint` validates AWS provider best practices and deprecated instance types.
  - Secret scanning (GitHub Secret Scanning / gitleaks check) blocks accidental credential commits.

---

## 9. Planned Phase 5 Security Verification Checklist

In Phase 5 & Phase 7, we will explicitly verify:
- [ ] Direct `curl` to S3 static bucket URL returns `403 AccessDenied`.
- [ ] Direct `curl` to ALB DNS without `X-Origin-Verify` header returns `403 Forbidden` (or times out if SG restricted to CloudFront prefix list).
- [ ] IMDSv1 query from inside EC2 (`curl http://169.254.169.254/latest/meta-data/`) returns `401 Unauthorized`.
- [ ] Direct connection attempt to RDS from outside `sg-app` fails; connection from FastAPI container succeeds over TLS (`ssl=true`).
- [ ] Zero IAM access keys exist in GitHub repository secrets.
- [ ] CloudTrail logs appear in the encrypted audit S3 bucket.
