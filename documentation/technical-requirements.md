# Technical Requirements Document (TRD)

**Project:** CloudTrack — Enterprise AWS Three-Tier Web Application
**Primary Region:** `us-east-1`
**IaC Toolchain:** Terraform `>= 1.10`, AWS Provider `~> 5.x`

---

## 1. Technology Stack & Justification

| Layer | Technology Choice | Why Selected |
| :--- | :--- | :--- |
| **Cloud Provider** | AWS (`us-east-1`) | Lowest reference on-demand pricing, broadest feature support, industry-standard enterprise cloud. |
| **IaC & State** | Terraform `>= 1.10` + S3 Remote State (`use_lockfile = true`) | Declarative, modular, provider-versioned IaC. S3 native lockfiles eliminate the cost and maintenance of legacy DynamoDB lock tables. |
| **Compute OS & Runtime** | Amazon Linux 2023 + Docker Engine | Long-term AWS-optimized Linux with pre-installed SSM Agent; Docker guarantees identical local-to-EC2 runtime behavior. |
| **Backend Framework** | Python 3.11+ with **FastAPI** + Uvicorn | Native `boto3` integration for Secrets Manager, built-in Pydantic validation, automatic OpenAPI docs (`/api/docs`), clean async/sync PostgreSQL handling. |
| **Database Engine** | Amazon RDS for PostgreSQL 16 | Open-source enterprise RDBMS, zero licensing fees, native TLS support, seamless Single-AZ to Multi-AZ toggle. |
| **Frontend Tier** | HTML5, CSS3, Vanilla JavaScript on Private S3 + CloudFront OAC | Clean decoupling of static presentation tier from backend compute; zero build-chain fragility; global edge caching. |
| **CI/CD** | GitHub Actions + AWS IAM OIDC | Automated formatting, linting, static security scanning, PR plans, and manually gated deployments with zero static AWS access keys. |

---

## 2. Networking Specifications

- **Custom VPC:** `10.0.0.0/16` (`enable_dns_support = true`, `enable_dns_hostnames = true`).
- **Availability Zones:** Two AZs (`us-east-1a`, `us-east-1b`).
- **Subnet Segmentation (6 Subnets):**
  - Public Subnets: `10.0.1.0/24`, `10.0.2.0/24` (ALB, optional NAT Gateway).
  - Private Application Subnets: `10.0.11.0/24`, `10.0.12.0/24` (EC2 ASG).
  - Private Database Subnets: `10.0.21.0/24`, `10.0.22.0/24` (RDS DB Subnet Group).
- **Routing & Egress:**
  - Public Route Table → Internet Gateway (`0.0.0.0/0`).
  - Private App Route Tables → Free **S3 Gateway VPC Endpoint** + optional **NAT Gateway** (`enable_nat_gateway`, `single_nat_gateway` variables).
  - Private DB Route Table → Local VPC (`10.0.0.0/16`) only; no route to IGW or NAT.
  - Optional Interface VPC Endpoints toggle (`enable_vpc_endpoints = false` by default) for air-gapped enterprise configurations.

---

## 3. Compute & Load Balancing Specifications

- **Application Load Balancer (ALB):**
  - Scheme: `internet-facing` in Public Subnets across 2 AZs.
  - Security Group: Restricts inbound ports (`80` / optional `443`) to CloudFront origin-facing managed prefix list (configurable).
  - Listener Rule: Enforces custom `X-Origin-Verify` header injected by CloudFront; unmatched requests receive fixed `403 Forbidden`.
  - Target Group: HTTP on port `8000`, target type `instance`, health check path `/api/health`, healthy threshold `2`, unhealthy threshold `3`, interval `30s`, timeout `5s`.
  - Optional HTTPS (`443`) listener when `acm_certificate_arn` is provided.
- **EC2 Launch Template & Auto Scaling Group:**
  - AMI: Latest official Amazon Linux 2023 x86_64 AMI resolved dynamically via SSM Parameter Store data source (`/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64`).
  - Instance Type: Configurable (`t3.micro` in `dev`, `t3.small` in `prod`).
  - Public IP: `associate_public_ip_address = false`.
  - Metadata Security: `http_endpoint = "enabled"`, `http_tokens = "required"` (**IMDSv2 enforced**).
  - Storage: Encrypted `gp3` root EBS volume (`delete_on_termination = true`).
  - Scaling: Target Tracking Policy on `ASGAverageCPUUtilization` (target `65%`).
  - Capacity Profiles: `dev` (`min=1, desired=1, max=2`), `prod` (`min=2, desired=2, max=6`).
  - Remote Access: **No EC2 Key Pair required**; managed exclusively via IAM Instance Profile + SSM Session Manager.

---

## 4. Database Specifications

- **Service:** Amazon RDS for PostgreSQL (Engine `16.x`).
- **Isolation:** `publicly_accessible = false`, attached to DB Subnet Group spanning both Private DB Subnets.
- **Security Group:** Inbound TCP `5432` strictly from App Tier Security Group ID.
- **Storage & Encryption:** Encrypted `gp3` (`storage_encrypted = true`), 20 GB allocated (`dev`), autoscaling enabled up to configurable ceiling (`prod`).
- **Secrets Management:** Credentials stored in KMS-encrypted **AWS Secrets Manager** secret; application connects via `psycopg` with `sslmode=require`.
- **Environment Switches:**
  - `dev`: `db.t4g.micro`, `multi_az = false`, `backup_retention_period = 1`, `deletion_protection = false`, `skip_final_snapshot = true`.
  - `prod`: `db.t4g.small`, `multi_az = true`, `backup_retention_period = 7`, `deletion_protection = true`, `skip_final_snapshot = false`.

---

## 5. Storage & CDN Specifications

- **Static Assets S3 Bucket:**
  - Block All Public Access: `true` (all 4 controls).
  - Encryption: Server-Side Encryption (`AES256` or `aws:kms`).
  - Versioning: Enabled.
  - Bucket Policy: Grants `s3:GetObject` **only** to `cloudfront.amazonaws.com` constrained by `AWS:SourceArn` matching our CloudFront distribution ARN; denies non-TLS (`aws:SecureTransport == false`).
- **Amazon CloudFront Distribution:**
  - Default Origin (`/*`): Private S3 bucket via **Origin Access Control (OAC)** with `CachingOptimized` policy.
  - API Origin (`/api/*`): ALB with `CachingDisabled` + `AllViewerExceptHostHeader` origin request policy + injected custom `X-Origin-Verify` header.
  - Viewer Protocol Policy: `redirect-to-https`, minimum protocol `TLSv1.2_2021`.
  - Price Class: `PriceClass_100` (North America & Europe) for cost optimization.
  - Custom Error Responses: Clean SPA fallback or error routing where appropriate without masking `/api/*` JSON errors.

---

## 6. Terraform & Remote State Specifications

- **Version Constraints:** `required_version = ">= 1.10.0"`, `aws ~> 5.80`, `random ~> 3.6`.
- **Remote State Architecture:**
  - Bootstrapped S3 bucket (`terraform/bootstrap/`) with versioning, SSE encryption, Block Public Access, and TLS-only bucket policy.
  - Backend block configured with `use_lockfile = true` (native S3 state locking) and `encrypt = true`.
  - Separate state keys per environment (`env/dev/terraform.tfstate`, `env/prod/terraform.tfstate`).
- **Module Architecture (`modules/`):**
  1. `vpc` — VPC, 6 subnets, IGW, route tables, configurable NAT Gateway, free S3 Gateway Endpoint, optional Interface Endpoints.
  2. `security` — Least-privilege Security Groups (ALB, App, RDS), EC2 IAM role/instance profile, Secrets Manager integration.
  3. `alb` — ALB, Target Group, HTTP/optional HTTPS listeners, `X-Origin-Verify` enforcement rule.
  4. `compute` — Launch Template (Docker + AL2023 + IMDSv2), Auto Scaling Group, Target Tracking Scaling Policy.
  5. `rds` — DB Subnet Group, Parameter Group (TLS enforcement), RDS PostgreSQL instance.
  6. `storage-cdn` — Private S3 static bucket, OAC, CloudFront multi-origin distribution, bucket policy.
  7. `monitoring` — CloudWatch Log Groups (with retention), CloudWatch Alarms, SNS topic, CloudTrail + encrypted audit S3 bucket.
- **Standardization:** Every module enforces `validation {}` blocks on critical inputs, consistent `default_tags` (`Project`, `Environment`, `ManagedBy`, `Owner`), and clean `outputs.tf`.

---

## 7. Application Specifications

- **Endpoints:**
  - `GET /api/health` — Fast liveness probe for ALB (returns HTTP `200` + instance metadata/status).
  - `GET /api/health/db` — Readiness probe validating live RDS PostgreSQL connectivity and TLS status.
  - `GET /api/items` — List IT assets / operational requests.
  - `POST /api/items` — Create a validated asset/request record.
  - `PATCH /api/items/{id}` — Update status/details.
  - `DELETE /api/items/{id}` — Remove a record.
- **Resilience:** Startup retry backoff when acquiring DB credentials from Secrets Manager or waiting on RDS readiness; structured JSON logging to `stdout` captured by Docker `awslogs` / CloudWatch Agent.

---

## 8. CI/CD & Quality Gates Specifications

- **Pull Request Workflow (Read-Only / Non-Mutating):**
  1. `terraform fmt -check -recursive`
  2. `terraform validate` across all modules and environments
  3. `tflint` (AWS ruleset)
  4. Security scanning (`trivy config` / `checkov`)
  5. `terraform plan` via IAM OIDC read/plan role (output posted as PR comment)
- **Controlled Deployment Workflow (Gated):**
  - Triggered manually (`workflow_dispatch`) targeting `dev` or `prod`.
  - Requires GitHub Environment **Required Reviewer approval** before `terraform apply` runs.
  - Uses short-lived OIDC credentials (`permissions: id-token: write`).
