# Enterprise-Grade AWS Three-Tier Web Application (`CloudTrack`)

[![AWS](https://img.shields.io/badge/AWS-us--east--1-FF9900?logo=amazonaws&logoColor=white)](https://aws.amazon.com/)
[![Terraform](https://img.shields.io/badge/Terraform-%3E%3D1.10-7B42BC?logo=terraform&logoColor=white)](https://www.terraform.io/)
[![FastAPI](https://img.shields.io/badge/Backend-Python%20FastAPI-009688?logo=fastapi&logoColor=white)](https://fastapi.tiangolo.com/)
[![PostgreSQL](https://img.shields.io/badge/Database-Amazon%20RDS%20PostgreSQL-4169E1?logo=postgresql&logoColor=white)](https://aws.amazon.com/rds/postgresql/)
[![Docker](https://img.shields.io/badge/Runtime-Docker%20on%20AL2023-2496ED?logo=docker&logoColor=white)](https://www.docker.com/)
[![CI/CD](https://img.shields.io/badge/CI%2FCD-GitHub%20Actions%20OIDC-2088FF?logo=githubactions&logoColor=white)](https://github.com/features/actions)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

> **Portfolio Project:** A production-inspired, Well-Architected **three-tier web application** on AWS built with modular **Terraform**, **Dockerized Python FastAPI**, **Amazon RDS PostgreSQL**, **Amazon CloudFront + S3 (OAC)**, **AWS Systems Manager Session Manager**, and keyless **GitHub Actions OIDC** CI/CD.

---

## Project Overview

**CloudTrack** is an Enterprise IT Service & Asset Operations Portal engineered to demonstrate real-world AWS Solutions Architect design patterns:

- **Presentation Tier (Edge & Static):** HTML/CSS/JavaScript frontend hosted in a **private Amazon S3 bucket** delivered globally via **Amazon CloudFront** with **Origin Access Control (OAC)**.
- **Application Tier (Compute):** Multi-origin CloudFront routes `/api/*` to an **Application Load Balancer (ALB)** in public subnets, which distributes traffic to **Dockerized Python FastAPI** containers running on **Amazon Linux 2023 EC2 instances** inside an **Auto Scaling Group** in **private application subnets**.
- **Database Tier (Persistence):** **Amazon RDS for PostgreSQL** deployed in isolated **private database subnets** across two Availability Zones (Single-AZ in `dev` for cost control; Multi-AZ in `prod` for high availability).
- **Zero-Trust Operations & Security:** No public IPs on EC2 or RDS, no SSH port 22 or Bastion hosts (managed via **SSM Session Manager**), runtime credentials from **AWS Secrets Manager**, **IMDSv2** enforced, **CloudTrail** auditing, and **Terraform remote state on S3 with native S3 lockfile support** (`use_lockfile = true`).
- **Cost-Controlled Environments:** All major hourly cost drivers (NAT Gateway count, RDS Multi-AZ, EC2 instance types and ASG counts, CloudWatch log retention) are parameterized via Terraform variables.

---

## High-Level Architecture

See the full architecture diagram in [architecture/architecture-diagram.mmd](architecture/architecture-diagram.mmd) and the complete 14-section design specification in [architecture/architecture.md](architecture/architecture.md).

```mermaid
flowchart TB
    User["End Users / Browser (HTTPS TLS 1.2+)"] --> CF["Amazon CloudFront (Multi-Origin CDN)"]
    CF -->|"/* via OAC"| S3Static["Private Amazon S3 (Static Frontend Assets)"]
    CF -->|"/api/* + X-Origin-Verify"| ALB["Application Load Balancer (Public Subnets, 2 AZs)"]
    ALB -->|"SG Chaining: TCP 8000"| ASG["EC2 Auto Scaling Group (Private App Subnets, Docker + FastAPI)"]
    ASG -->|"SG Chaining: TCP 5432 + TLS"| RDS["Amazon RDS PostgreSQL (Private DB Subnets, Single-AZ Dev / Multi-AZ Prod)"]
    ASG -.->|"IAM Instance Role"| SM["AWS Secrets Manager (RDS Credentials)"]
    ASG -.->|"SSM Agent"| SSM["AWS Systems Manager Session Manager (No SSH)"]
    ASG -.->|"Logs & Metrics"| CW["Amazon CloudWatch + Alarms + SNS"]
```

---

## Repository Structure

```text
aws-three-tier-web-application/
├── README.md                              # Project overview & quick navigation
├── LICENSE                                # MIT License
├── .gitignore                             # Strict Terraform, secrets, Python & OS ignore rules
├── architecture/
│   ├── architecture.md                    # Complete 14-section AWS architecture specification
│   └── architecture-diagram.mmd           # Full Mermaid architecture diagram
├── documentation/
│   ├── business-requirements.md           # Business context, stakeholders, SLA/RTO/RPO targets
│   ├── technical-requirements.md          # Detailed technical specs & stack justification
│   ├── cost-estimation.md                 # Hourly & monthly us-east-1 cost breakdown + NAT vs VPCE math
│   └── cleanup-guide.md                   # Complete teardown & terraform destroy runbook
├── security/
│   └── security-architecture.md           # Defense-in-depth, SG matrix, OIDC, OAC, TLS & remote state security
├── terraform/
│   ├── bootstrap/                         # One-time S3 remote state + native lockfile bootstrap (Phase 3.1)
│   ├── modules/                           # Reusable Terraform modules: networking (3.2), security, alb, compute, rds, storage-cdn, monitoring
│   └── environments/
│       ├── dev/                           # Cost-optimized development root stack
│       └── prod/                          # High-availability Multi-AZ production root stack
├── modules/                               # Documentation pointer to terraform/modules/
├── environments/                          # Documentation pointer to terraform/environments/
├── application/                           # Dockerized FastAPI backend & S3 static frontend (Phase 4)
├── scripts/                               # Bootstrap, health check, deployment & teardown helpers (Phases 4–8)
├── monitoring/                            # CloudWatch dashboards, alarm definitions & troubleshooting guides (Phase 9)
└── .github/
    └── workflows/                         # Terraform fmt/validate/lint/security scan, PR plan & gated apply (Phase 6)
```

---

## Documentation Index

| Document | Purpose |
| :--- | :--- |
| [Architecture Documentation](architecture/architecture.md) | 14-section Solutions Architect specification (networking, security, HA/DR, remote state, CloudFront-to-ALB, egress). |
| [Architecture Diagram (Mermaid)](architecture/architecture-diagram.mmd) | Visual diagram of VPC, AZs, subnets, compute, RDS, S3/CloudFront, security, monitoring, and CI/CD. |
| [Business Requirements](documentation/business-requirements.md) | Enterprise scenario, business goals, user personas, availability and recovery objectives. |
| [Technical Requirements](documentation/technical-requirements.md) | Concrete AWS service configurations, framework rationale, and non-functional constraints. |
| [Security Architecture](security/security-architecture.md) | Defense-in-depth controls, SG matrix, CloudFront 55-rule guard, IAM/OIDC, Secrets Manager, and KMS isolation. |
| [Cost Estimation & Optimization](documentation/cost-estimation.md) | Transparent `us-east-1` pricing (no Free Tier assumptions), hourly lab costs, and NAT vs. VPC Endpoint analysis. |
| [Deployment Guide](documentation/deployment-guide.md) | Cost-safe, step-by-step bootstrap, `dev` deployment, application rollout, and GitHub OIDC setup. |
| [Testing & Validation Guide](documentation/testing-validation.md) | Offline IaC/pytest validation and live AWS security, health, DB TLS, and failure-recovery tests with expected results. |
| [Monitoring & Troubleshooting Runbook](monitoring/troubleshooting-runbook.md) | SSM diagnostics, CloudWatch log tailing, and step-by-step failure remediation runbooks. |
| [Cleanup & Teardown Guide](documentation/cleanup-guide.md) | Safe `terraform destroy` procedure and post-cleanup AWS CLI billing audit (`scripts/verify-cleanup.ps1`). |
| [Solutions Architect Interview Guide](documentation/interview-architecture-guide.md) | Deep-dive architectural rationale for 10 real-world AWS design trade-offs made in CloudTrack. |
| [Portfolio Showcase (Screenshots, LinkedIn & CV)](documentation/portfolio-showcase.md) | 12-item screenshot checklist, LinkedIn launch post, and tailored CV/resume bullets. |
| [Phase Implementation Log](PHASE_PROGRESS.md) | Complete status tracker across Phases 1–3.12. |

---

## Cost & Safety Guardrails

> **Warning:** This repository provisions real AWS resources that incur charges **even when idle** (NAT Gateway, ALB, RDS, EC2, Public IPv4 addresses, Secrets Manager). Do **not** assume AWS Free Tier eligibility.
>
> - Review [documentation/cost-estimation.md](documentation/cost-estimation.md) before running `terraform apply`.
> - Use the `dev` environment for short testing sessions (~2–4 hours = **< \$0.50**) and immediately run the [Cleanup Guide](documentation/cleanup-guide.md) afterward.
> - Production deployments require explicit manual approval in GitHub Actions—never automated on merge without review.

---

## Project Implementation Status

- [x] **Phase 1:** Requirements gathering & architecture design review
- [x] **Phase 2:** Repository structure, architecture documentation, Mermaid diagram, security outline & cost model
- [x] **Phase 3.1–3.7 & 3.9:** Complete modular Terraform infrastructure (`bootstrap`, `networking`, `security`, `alb`, `compute`, `rds`, `storage-cdn`, `monitoring`) wired into `dev` & `prod`
- [x] **Phase 3.8:** Dockerized Python FastAPI backend (PostgreSQL + Secrets Manager + `pytest`) & static S3 HTML/CSS/JS dashboard
- [x] **Phase 3.10:** Keyless GitHub Actions CI/CD pipelines (`terraform-ci.yml`, manual-approval `terraform-deploy.yml`, `application-ci.yml`) + AWS IAM OIDC bootstrap (`oidc.tf`)
- [x] **Phase 3.11–3.12:** Testing procedures, troubleshooting runbook, CloudWatch dashboard, PowerShell automation scripts, SA interview guide, deployment guide & portfolio showcase
- [ ] **Local CLI Validation & Controlled AWS Deployment:** Pending local Terraform `>= 1.10` / Python execution and your explicit deployment approval (zero AWS resources provisioned yet)

---

## License

This project is licensed under the MIT License — see [LICENSE](LICENSE) for details.
