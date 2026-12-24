# Enterprise-Grade AWS Three-Tier Web Application — Architecture Specification

**Project Name:** CloudTrack (Enterprise IT Service & Asset Operations Portal)
**Repository:** `aws-three-tier-web-application`
**Primary Region:** `us-east-1` (N. Virginia)
**Document Version:** 1.0 (Phase 2 Design Baseline)

---

## 1. Project Overview

**CloudTrack** is a secure, scalable, highly available three-tier web application architected according to the **AWS Well-Architected Framework** (Operational Excellence, Security, Reliability, Performance Efficiency, Cost Optimization, and Sustainability).

The architecture cleanly separates:
1. **Presentation Tier (Global Edge):** Static HTML, CSS, and JavaScript assets hosted in a private Amazon S3 bucket and delivered globally through Amazon CloudFront using Origin Access Control (OAC).
2. **Application Tier (Private Compute):** Dockerized Python FastAPI microservices running on Amazon Linux 2023 EC2 instances inside an Auto Scaling Group across private application subnets, fronted by an Application Load Balancer (ALB).
3. **Database Tier (Isolated Persistence):** Amazon RDS for PostgreSQL deployed inside isolated private database subnets with zero internet routing and strict Security Group chaining.

All infrastructure is provisioned using modular **Terraform** backed by an encrypted, versioned **Amazon S3 remote state bucket with S3 native lockfile support** (`use_lockfile = true`), and validated/deployed through **GitHub Actions** using keyless **AWS IAM OIDC** federation.

---

## 2. Business Requirements

A complete breakdown is maintained in [documentation/business-requirements.md](../documentation/business-requirements.md). Core drivers include:
- **Zero Public Exposure of Compute and Data:** Neither application servers nor databases may hold public IP addresses or accept direct internet connections.
- **High Availability & Resilience:** Production workloads must withstand single-instance failures automatically and tolerate a full Availability Zone outage via multi-AZ load balancing, Auto Scaling, and Multi-AZ RDS.
- **Cost Discipline for Learners & Dev Teams:** Development environments must minimize idle hourly charges through configurable toggles (Single-AZ RDS, optional single NAT Gateway, minimal EC2 capacity, short log retention).
- **Operational Auditability:** All AWS control-plane activity must be logged via CloudTrail, and administrative server access must occur exclusively via audited AWS Systems Manager Session Manager sessions (no SSH keys or Bastion hosts).

---

## 3. Technical Requirements

Detailed specifications are documented in [documentation/technical-requirements.md](../documentation/technical-requirements.md). Key architectural decisions locked in Phase 1:
- **Region:** `us-east-1` across two Availability Zones (`us-east-1a`, `us-east-1b`).
- **Compute Packaging:** Docker Engine on Amazon Linux 2023 EC2 instances (`IMDSv2` required).
- **Application Framework:** Python 3.11+ with **FastAPI** and Uvicorn/Gunicorn.
- **Database Engine:** **Amazon RDS for PostgreSQL** (Single-AZ in `dev`, Multi-AZ in `prod`).
- **Frontend Delivery:** Static HTML/CSS/JS on private S3 behind CloudFront OAC.
- **Routing Strategy:** CloudFront multi-origin routing (`/*` → S3 static frontend, `/api/*` → ALB dynamic API).
- **CI/CD & IaC:** Terraform `>= 1.10` with S3 native state locking (`use_lockfile = true`) and GitHub Actions via AWS IAM OIDC.

---

## 4. Architecture Diagram

The full Mermaid diagram source is located at [architecture-diagram.mmd](architecture-diagram.mmd) and renders natively in GitHub:

- **AWS Region:** `us-east-1` spanning `us-east-1a` and `us-east-1b`.
- **VPC:** `10.0.0.0/16` segmented into 6 subnets (2 Public, 2 Private App, 2 Private DB).
- **Edge & CDN:** CloudFront distribution with two origins (Private S3 via OAC and Public ALB with origin verification).
- **Platform Services:** AWS Secrets Manager, KMS, CloudWatch, SNS, CloudTrail, Systems Manager Session Manager, IAM OIDC, and Terraform Remote State S3.

---

## 5. AWS Services and Their Purposes

| Service | Tier / Domain | Architectural Purpose |
| :--- | :--- | :--- |
| **Amazon VPC** | Networking | Isolated virtual network (`10.0.0.0/16`) with custom route tables, IGW, and 3-tier subnet segmentation. |
| **NAT Gateway** *(Optional)* | Networking | Controlled outbound internet access for private EC2 instances (Docker pulls, OS updates, AWS APIs). Configurable: off, single-AZ (`dev`), or multi-AZ (`prod`). |
| **S3 Gateway VPC Endpoint** | Networking | **Free (\$0/hr)** private routing from Private App subnets directly to Amazon S3 without traversing a NAT Gateway. |
| **Amazon CloudFront + OAC** | Presentation / Edge | Global CDN caching for static assets, unified HTTPS TLS 1.2+ entry point, and multi-origin routing to S3 and ALB. |
| **Amazon S3** | Storage & State | Three purpose-separated buckets: (1) Static Frontend Assets, (2) CloudTrail/Audit Logs, (3) Terraform Remote State. All private and encrypted. |
| **Application Load Balancer** | Application Entry | Layer-7 HTTP/HTTPS load balancing, `/api/health` target health checks, and CloudFront origin-header enforcement. |
| **Amazon EC2 + Launch Template + ASG** | Application Compute | Immutable-style Docker hosts running FastAPI across 2 AZs with self-healing replacement and CPU target tracking scaling. |
| **Amazon RDS (PostgreSQL)** | Database | Managed relational database with encrypted storage, automated backups, DB subnet group isolation, and optional Multi-AZ synchronous standby. |
| **AWS Secrets Manager** | Security | Encrypted storage and runtime retrieval of RDS database credentials using EC2 IAM instance profile authentication. |
| **AWS KMS** | Security | Customer-managed or AWS-managed encryption keys protecting RDS, EBS, S3, Secrets Manager, and CloudWatch Logs. |
| **AWS IAM + OIDC Provider** | Identity & Access | Least-privilege EC2 instance profiles and keyless GitHub Actions deployment federation. |
| **AWS Systems Manager (SSM)** | Operations | Browser/CLI Session Manager access to private EC2 instances without SSH keys, port 22, or Bastion hosts. |
| **Amazon CloudWatch + SNS** | Monitoring | Centralized container/system logs, infrastructure metrics, threshold alarms, and email/webhook alerting. |
| **AWS CloudTrail** | Governance | Account-level audit trail of AWS API calls stored in an encrypted S3 bucket with lifecycle policies. |

---

## 6. Network Architecture

### 6.1 VPC & Subnet CIDR Plan (`10.0.0.0/16`)

| Subnet Name | Availability Zone | CIDR Block | Route Table | Outbound Path |
| :--- | :--- | :--- | :--- | :--- |
| `public-az1` | `us-east-1a` | `10.0.1.0/24` | `rt-public` | `0.0.0.0/0` → Internet Gateway |
| `public-az2` | `us-east-1b` | `10.0.2.0/24` | `rt-public` | `0.0.0.0/0` → Internet Gateway |
| `private-app-az1` | `us-east-1a` | `10.0.11.0/24` | `rt-app-az1` | `pl-s3` → S3 Gateway Endpoint; `0.0.0.0/0` → NAT GW A *(if enabled)* |
| `private-app-az2` | `us-east-1b` | `10.0.12.0/24` | `rt-app-az2` | `pl-s3` → S3 Gateway Endpoint; `0.0.0.0/0` → NAT GW B (`prod`) or NAT GW A (`dev`) *(if enabled)* |
| `private-db-az1` | `us-east-1a` | `10.0.21.0/24` | `rt-db` | Local VPC (`10.0.0.0/16`) **ONLY** |
| `private-db-az2` | `us-east-1b` | `10.0.22.0/24` | `rt-db` | Local VPC (`10.0.0.0/16`) **ONLY** |

### 6.1.1 Implemented Networking Hardening (Phase 3.2 — `terraform/modules/networking/`)
- **DNS Resolution:** `enable_dns_support = true` and `enable_dns_hostnames = true` enabled on the VPC (required for RDS private endpoints, VPC endpoints, and internal AWS service resolution).
- **Zero Auto-Assigned Public IPs:** `map_public_ip_on_launch = false` across all six subnets (including public subnets—ALBs and NAT Gateways allocate their own public IPs/EIPs explicitly).
- **Default Security Group Lockdown:** `aws_default_security_group` removes all default ingress and egress rules on the VPC's default SG.
- **Per-AZ Private App Route Tables:** Two separate private application route tables exist even when `single_nat_gateway = true`, enabling zero-downtime switching between `single_nat_gateway = true` (`dev`) and `false` (`prod`) without recreating route tables.
- **VPC Flow Logs:** Publishes VPC network metadata to CloudWatch Logs (`/aws/vpc/<project>-<env>/flow-logs`) using a least-privilege IAM role protected by `aws:SourceAccount` confused-deputy conditions. Configurable retention and traffic type (`REJECT` + 7 days in `dev` to minimize ingestion cost; `ALL` + 30 days in `prod`).

### 6.2 How Private EC2 Instances Access SSM, Secrets Manager, CloudWatch, and Docker Images

Because EC2 instances reside in **private subnets with no public IP addresses**, they require an explicit private egress path to reach AWS service endpoints (`ssm`, `ssmmessages`, `ec2messages`, `secretsmanager`, `logs`, `monitoring`) and container/package registries:

#### Option A: NAT Gateway Mode (`enable_nat_gateway = true`) — *Recommended for Dev Labs & General Workloads*
- Private App route tables forward `0.0.0.0/0` to a NAT Gateway in a public subnet (1 shared NAT in `dev` via `single_nat_gateway = true`; 1 per AZ in `prod` via `single_nat_gateway = false`).
- **Pros:** Supports SSM Session Manager, Secrets Manager, CloudWatch Logs, Amazon Linux 2023 `dnf` security patches, and Docker image pulls seamlessly. For a 3-hour learning lab before `terraform destroy`, 1 NAT Gateway costs only **~\$0.14**.
- **Also paired with:** Free **S3 Gateway VPC Endpoint** so S3 traffic never incurs NAT data-processing charges (\$0.045/GB saved).

#### Option B: Zero-NAT / VPC Interface Endpoints Mode (`enable_nat_gateway = false`, optional `enable_vpc_endpoints = true`)
- To reach AWS APIs completely privately without a NAT Gateway, AWS PrivateLink **Interface VPC Endpoints** are required for:
  1. `com.amazonaws.us-east-1.ssm`
  2. `com.amazonaws.us-east-1.ssmmessages`
  3. `com.amazonaws.us-east-1.ec2messages`
  4. `com.amazonaws.us-east-1.secretsmanager`
  5. `com.amazonaws.us-east-1.logs`
  6. *(Plus `ecr.api` + `ecr.dkr` if pulling images from private Amazon ECR without internet access)*
- **Critical Cost Trade-Off:** Each Interface Endpoint costs ~\$0.01/hr **per AZ** (~\$7.20/month/AZ). Five endpoints in 1 AZ cost **~\$36/month** (more than 1 NAT Gateway at ~\$32.85/month), and in 2 AZs cost **~\$72/month**! Furthermore, public package installation (`dnf install docker`) will fail without internet egress unless using a pre-baked golden AMI + ECR endpoints.
- **Architectural Recommendation:** Keep `enable_nat_gateway` and `enable_vpc_endpoints` both configurable. Use **Single NAT Gateway (`dev`)** for interactive builds/labs, **Multi-AZ NAT Gateway (`prod`)** for HA workloads, and evaluate Interface Endpoints only in strict air-gapped enterprise environments or when monthly AWS API data transfer exceeds ~700 GB (where PrivateLink's lower per-GB cost beats NAT Gateway's \$0.045/GB fee).

---

## 7. Security Architecture

Full details are provided in [security/security-architecture.md](../security/security-architecture.md). Key design highlights:

### 7.1 CloudFront-to-ALB Origin Security & HTTPS Configuration

A classic weakness in three-tier AWS deployments is leaving the ALB open to the public internet so attackers can bypass CloudFront directly. We mitigate this using **two layered controls**:

1. **Network Layer — AWS-Managed CloudFront Prefix List:**
   The ALB Security Group can restrict inbound HTTP/HTTPS traffic exclusively to the AWS-managed prefix list `com.amazonaws.global.cloudfront.origin-facing` (configurable via `restrict_alb_to_cloudfront = true`), blocking arbitrary internet scanners from reaching the ALB IP addresses.
2. **Application Layer — Custom Origin Verification Header (`X-Origin-Verify`):**
   Because the CloudFront prefix list is shared across *all* CloudFront distributions globally, network filtering alone cannot stop another AWS customer's CloudFront distribution from pointing at your ALB. Therefore:
   - CloudFront injects a secret custom header `X-Origin-Verify: <random-high-entropy-token>` on every origin request to the ALB.
   - The ALB listener evaluates a priority rule: **only requests carrying the exact `X-Origin-Verify` header are forwarded to the FastAPI Target Group**; all other requests receive a fixed **`403 Forbidden`** response directly from the ALB.
3. **HTTPS / TLS Configuration (Honest Dev vs. Prod Posture):**
   - **Viewer ↔ CloudFront:** Always **HTTPS (`redirect-to-https`, TLS 1.2+)** using either CloudFront's default `*.cloudfront.net` certificate (zero cost in `dev`) or a custom ACM certificate (`prod`).
   - **CloudFront ↔ ALB:**
     - **Dev (No Custom Domain):** Without a domain registered in Route 53/DNS, AWS Certificate Manager (ACM) cannot issue a public TLS certificate for the default `*.elb.amazonaws.com` hostname. Thus, `dev` transparently uses `HTTP (80)` between CloudFront and ALB over the AWS backbone while enforcing `X-Origin-Verify` and CloudFront prefix-list restrictions.
     - **Prod (Custom Domain + ACM Certificate):** When `acm_certificate_arn` is supplied, Terraform enables an **ALB HTTPS (443) listener** with `ELBSecurityPolicy-TLS13-1-2-2021-06`, configures HTTP (80) → HTTPS (443) redirect, and sets CloudFront `origin_protocol_policy = "https-only"` for strict **end-to-end TLS encryption**.

### 7.2 Terraform Remote State Security Architecture (S3 Native Lockfile)

To eliminate local `terraform.tfstate` exposure and avoid the operational overhead/cost of a legacy DynamoDB lock table, this project uses **Terraform `>= 1.10` S3 native state locking (`use_lockfile = true`)**:
- **Dedicated S3 State Bucket** created via a one-time bootstrap stack (`terraform/bootstrap/`).
- **Versioning Enabled:** Preserves full state history for accidental overwrite/corruption recovery.
- **Encryption at Rest:** Server-side encryption (`AES256` or `aws:kms`) enforced via bucket policy.
- **Public Access Blocked:** All four S3 Block Public Access flags set to `true`.
- **Encryption in Transit Enforced:** Bucket policy explicitly denies any request where `aws:SecureTransport == "false"`.
- **Concurrency Protection:** Native S3 conditional-write lockfile (`*.tflock`) prevents concurrent `terraform apply` corruption without provisioning DynamoDB.
- **Least-Privilege Access:** Only the designated admin/CI OIDC IAM role is authorized to read/write state prefixes (`env/dev/terraform.tfstate`, `env/prod/terraform.tfstate`).

---

## 8. Application Deployment Workflow

1. **Infrastructure Provisioning (Terraform):** VPC, Security Groups, IAM roles, RDS, Secrets Manager secret, ALB, Launch Template, ASG, S3, CloudFront, and CloudWatch are provisioned via modular Terraform.
2. **Backend Compute Bootstrap (EC2 User Data + Docker):**
   - Amazon Linux 2023 instances boot inside Private App Subnets with an IAM Instance Profile.
   - User Data installs/enables Docker Engine and CloudWatch Agent, retrieves the FastAPI application bundle from the private S3 deployment prefix (via the free S3 Gateway Endpoint) or builds/runs the container image cleanly.
   - FastAPI container starts on port `8000`, fetches RDS credentials dynamically from AWS Secrets Manager via `boto3`, runs idempotent DB schema initialization, and exposes `/api/health` (liveness) and `/api/health/db` (readiness).
3. **Frontend Static Asset Deployment (S3 + CloudFront):**
   - Static HTML/CSS/JS assets are synced to the private S3 static bucket (`aws s3 sync`) and CloudFront cache invalidation (`/*`) publishes the update globally.
4. **CI/CD Governance (GitHub Actions OIDC):**
   - Pull Requests automatically run `terraform fmt -check`, `terraform validate`, `tflint`, security scanning (`trivy`/`checkov`), and `terraform plan` (posted to PR).
   - `terraform apply` never runs automatically on PRs; it requires explicit manual workflow approval via a protected GitHub Environment (`dev` / `prod`).

---

## 9. Database Architecture

- **Engine:** Amazon RDS for PostgreSQL 16.x.
- **Network Isolation:** Placed in a DB Subnet Group spanning `private-db-az1` and `private-db-az2` with `publicly_accessible = false`.
- **Access Control:** RDS Security Group accepts inbound TCP `5432` **exclusively** from the Application Tier Security Group ID.
- **Credentials:** Randomly generated strong password stored in AWS Secrets Manager (`manage_master_user_password` or dedicated KMS-encrypted secret). Application connects over TLS (`sslmode=require`).
- **Environment Profiles:**
  - **`dev`:** `db.t4g.micro`, Single-AZ (`multi_az = false`), 20 GB encrypted `gp3`, 1-day backup retention, `deletion_protection = false`, `skip_final_snapshot = true` (enables fast, clean `terraform destroy`).
  - **`prod`:** `db.t4g.small`+, **Multi-AZ (`multi_az = true`)** with automatic synchronous standby failover (~60–120s), encrypted `gp3` with autoscaling storage, 7–14 day automated backups, `deletion_protection = true`, final snapshot enabled.

---

## 10. Monitoring and Logging

- **Application & Container Logs:** Docker `awslogs` log driver or CloudWatch Agent ships FastAPI structured JSON logs and system logs to CloudWatch Log Groups (`/cloudtrack/<env>/app`, `/cloudtrack/<env>/system`) with explicit retention policies (`7` days in `dev`, `30` days in `prod`).
- **Core CloudWatch Alarms (routed to SNS):**
  - `ALB UnhealthyHostCount > 0` for 2 consecutive periods.
  - `ALB HTTPCode_ELB_5XX_Count >= 5` in 5 minutes.
  - `ASG Average CPUUtilization > 80%` (scaling triggers at 65%).
  - `RDS CPUUtilization > 80%`, `FreeStorageSpace < 2 GB`, `DatabaseConnections > threshold`.
- **Audit Logging:** AWS CloudTrail records management events to an encrypted S3 audit bucket with lifecycle transition/expiration rules.

---

## 11. High Availability and Scalability

| Failure / Load Scenario | Architectural Mitigation |
| :--- | :--- |
| **Single EC2 Crash / Container Hang** | ALB `/api/health` check marks instance unhealthy → ASG terminates and launches a healthy replacement automatically. |
| **Traffic Spike** | ASG Target Tracking Scaling Policy adds EC2 instances across both AZs up to `max_size`; CloudFront absorbs static traffic spikes at the edge. |
| **Availability Zone Outage (`prod`)** | ALB routes traffic solely to healthy AZ; ASG maintains capacity in surviving AZ; Multi-AZ NAT Gateway preserves egress; Multi-AZ RDS promotes standby automatically. |
| **Static Asset Surge** | CloudFront serves cached HTML/CSS/JS directly from edge POPs with minimal origin hit rate. |

---

## 12. Disaster Recovery Considerations

- **Backup & Restore (`dev`):** Automated daily RDS snapshots (1-day retention), S3 versioning on static assets and Terraform state, full infrastructure reproducible from Git + Terraform in ~15 minutes.
- **Pilot Light / Warm Multi-AZ (`prod`):**
  - **RPO:** Near-zero for AZ failure (Multi-AZ synchronous RDS replication); <= 5 minutes for point-in-time recovery (PITR) via RDS transaction logs.
  - **RTO:** ~1–2 minutes for automatic RDS AZ failover; ~15–20 minutes for full regional rebuild from Terraform + cross-region snapshot copy (documented future enhancement).

---

## 13. Cost Optimization

Detailed hourly and monthly math is documented in [documentation/cost-estimation.md](../documentation/cost-estimation.md). Core principles:
- **Zero Free-Tier Assumptions:** Every resource is priced transparently at `us-east-1` on-demand rates.
- **All Expensive Components Configurable:** `enable_nat_gateway`, `single_nat_gateway`, `rds_multi_az`, `rds_instance_class`, `ec2_instance_type`, `asg_min_size`/`asg_desired_capacity`, `log_retention_days`, and `enable_vpc_endpoints`.
- **Free S3 Gateway Endpoint:** Eliminates NAT data-processing charges for S3 transfers.
- **Ephemeral Dev Lab Workflow:** Running `dev` for a 3-hour testing session and executing `terraform destroy` keeps total spend under **\$0.50**.

---

## 14. Security Best Practices Summary

- Never commit `.tfstate`, `.tfvars` with secrets, `.env`, or AWS keys (enforced via `.gitignore` and CI checks).
- Enforce `IMDSv2` on every EC2 instance; disable public IPs on EC2 and RDS.
- Prefer **SSM Session Manager** over SSH/Bastion hosts.
- Authenticate GitHub Actions via **IAM OIDC** scoped to exact repository, branch, and environment—zero static IAM access keys.
- Run automated static security scanning (`trivy` / `checkov`) and `tflint` on every Pull Request before human approval.
