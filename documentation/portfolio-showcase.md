# Portfolio Showcase — Screenshots Checklist, LinkedIn Post & CV Summary

---

## 1. Portfolio Screenshots Checklist (Capture Before Running `terraform destroy`!)

Store sanitized screenshots (blur/redact your AWS Account ID!) in a `screenshots/` folder once you deploy your first 3-hour `dev` lab session:

- [ ] **01 — CloudTrack Web Application UI (HTTPS CloudFront URL):** Showing green `API: Healthy (dev)` and `RDS PostgreSQL: Connected (TLS)` badges + sample operational records.
- [ ] **02 — VPC Resource Map (AWS VPC Console):** Clearly illustrating `10.0.0.0/16`, 6 subnets across `us-east-1a`/`us-east-1b`, IGW, NAT Gateway, S3 Gateway Endpoint, and isolated DB route table.
- [ ] **03 — Security Group Chaining (EC2 Console):** Inbound rules of `sg-app` (source = `sg-alb` port 8000 only) and `sg-db` (source = `sg-app` port 5432 only; zero SSH 22).
- [ ] **04 — ALB Target Group Health & `X-Origin-Verify` Listener Rule:** Showing private EC2 target `healthy` and `403` default rule.
- [ ] **05 — Direct Bypass Blocked Proof:** Terminal showing `curl` to S3 static URL returning `403 Forbidden` and direct ALB access blocked.
- [ ] **06 — SSM Session Manager Keyless Terminal:** Private EC2 shell via SSM showing `docker ps` running `cloudtrack-api` and IMDSv1 returning `401 Unauthorized`.
- [ ] **07 — Amazon RDS PostgreSQL Configuration:** Showing `Publicly accessible: No`, `Storage encrypted: Enabled`, and Secrets Manager managed password.
- [ ] **08 — CloudFront Distribution Origins & Behaviors:** Showing S3 OAC (`/*`) and ALB (`/api/*`) multi-origin routing.
- [ ] **09 — CloudWatch Alarms & Structured JSON App Logs:** Showing all 6 alarms in `OK` state and live JSON logs in `/cloudtrack/dev/app`.
- [ ] **10 — AWS CloudTrail Audit Logs in Encrypted S3 Bucket:** Confirming governance trail delivery.
- [ ] **11 — GitHub Actions CI/CD Green Checks:** Showing `terraform fmt`, `validate`, `tflint`, `trivy`, `pytest`, and OIDC `terraform plan` passing.
- [ ] **12 — Clean `terraform destroy` & `verify-cleanup.ps1` Output:** Demonstrating disciplined FinOps / cost control.

---

## 2. LinkedIn Project Post Draft

> I just built **CloudTrack**, an enterprise-grade **AWS Three-Tier Web Application** provisioned end-to-end with modular **Terraform (`>= 1.10`)** and keyless **GitHub Actions OIDC** CI/CD!
>
> **What makes this architecture production-inspired rather than a basic demo:**
> - **3-Tier Custom VPC (`10.0.0.0/16` across 2 AZs):** Separate Public, Private App, and Isolated DB subnets, free S3 Gateway VPC Endpoint, VPC Flow Logs, and locked-down default Security Group.
> - **CloudFront Multi-Origin + Origin Hardening:** Static HTML/CSS/JS served from private S3 via **Origin Access Control (OAC)** (`/*`) and dynamic **Dockerized Python FastAPI** traffic routed to an ALB (`/api/*`) protected by the AWS-managed CloudFront prefix list (explicitly respecting the 55/60 SG rule quota) + a secret `X-Origin-Verify` header rule returning `403` on direct bypass attempts.
> - **Zero SSH, Zero Bastion, Zero Hardcoded Secrets:** Private Amazon Linux 2023 EC2 instances enforce **IMDSv2** (`hop_limit = 2` for Docker), authenticate admin sessions exclusively via **AWS SSM Session Manager**, and fetch **Amazon RDS PostgreSQL** credentials at runtime from **AWS Secrets Manager** (`manage_master_user_password = true` so DB passwords never even enter Terraform state!).
> - **Modern IaC & FinOps:** Terraform `>= 1.10` **S3 native lockfile (`use_lockfile = true`)** remote state (zero DynamoDB lock table needed), automated `tflint` + `trivy` + `pytest` CI pipelines, manually gated deployments via **AWS IAM OIDC**, and configurable `dev` vs `prod` cost profiles (~`$0.37` for a 3-hour dev lab!).
>
> Check out the full repository, architecture diagrams, runbooks, and cost model here: `<YOUR_GITHUB_REPO_URL>`
>
> `#AWS` `#SolutionsArchitect` `#Terraform` `#DevOps` `#CloudSecurity` `#FastAPI` `#Docker` `#PostgreSQL` `#CloudEngineering`

---

## 3. CV / Resume Project Summary Bullets

**Enterprise-Grade AWS Three-Tier Web Application (`CloudTrack`)** | *AWS, Terraform, Docker, Python FastAPI, PostgreSQL, GitHub Actions*
- Architected and codified a Well-Architected three-tier AWS platform across two Availability Zones using 7 reusable **Terraform (`>= 1.10`)** modules (`networking`, `security`, `alb`, `compute`, `rds`, `storage-cdn`, `monitoring`) with isolated `dev`/`prod` stacks and encrypted S3 remote state using **native S3 lockfile support (`use_lockfile = true`)**.
- Hardened network and edge security with strict SG-to-SG chaining (`CloudFront → ALB → Private EC2 → Isolated RDS`), **CloudFront Origin Access Control (OAC)**, ALB `X-Origin-Verify` anti-bypass enforcement, **IMDSv2**, **SSM Session Manager** (eliminating SSH/Bastion hosts), and **AWS CloudTrail** + VPC Flow Logs auditing.
- Engineered a non-root containerized **Python FastAPI** REST API with automated `pytest` tests and **Amazon RDS PostgreSQL** TLS persistence (`rds.force_ssl = 1`), retrieving credentials dynamically via **AWS Secrets Manager** (`manage_master_user_password = true` — zero DB secrets in Git or Terraform state).
- Built keyless **GitHub Actions CI/CD** pipelines authenticated via **AWS IAM OIDC** enforcing `terraform fmt`, `validate`, `tflint`, `trivy` IaC security scanning, PR plans, and manual environment-approved deployments alongside FinOps cost controls and automated cleanup verification.
