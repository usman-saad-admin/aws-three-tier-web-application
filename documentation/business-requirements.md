# Business Requirements Document (BRD)

**Project:** CloudTrack — Enterprise IT Service & Asset Operations Portal
**Repository:** `aws-three-tier-web-application`
**Owner:** Cloud Infrastructure & Architecture Team
**Target Region:** `us-east-1`

---

## 1. Executive Summary

Modern enterprise IT operations teams require a reliable, auditable web platform to track infrastructure assets, log operational incidents, and monitor service health across departments. Legacy single-server deployments suffer from single points of failure, poor scalability during incident spikes, manual configuration drift, and unencrypted credential management.

**CloudTrack** solves these challenges by implementing an **enterprise-grade three-tier AWS architecture** managed entirely through Infrastructure as Code (Terraform) and governed by automated security and CI/CD controls.

---

## 2. Business Objectives

| ID | Objective | Measurable Success Criteria |
| :--- | :--- | :--- |
| **BO-01** | **Eliminate Single Points of Failure (Prod)** | Zero manual intervention required to recover from an EC2 instance failure or an Availability Zone outage in production. |
| **BO-02** | **Enforce Enterprise Security Posture** | 0 public IP addresses on compute/database tiers, 0 hardcoded secrets in Git, 0 long-lived CI/CD IAM access keys, 100% encrypted storage. |
| **BO-03** | **Deliver Low-Latency Global UI** | Static frontend assets cached at CloudFront edge locations with HTTPS enforced globally. |
| **BO-04** | **Enable Predictable Cost Governance** | Development environments configurable for minimal hourly cost (< $0.50 per 3-hour test lab) with documented teardown procedures. |
| **BO-05** | **Standardize Repeatability & Auditability** | 100% of infrastructure reproducible via version-controlled Terraform modules with remote state locking and PR-based review gates. |

---

## 3. Stakeholders & User Personas

| Persona | Role | Key Needs |
| :--- | :--- | :--- |
| **IT Operations Analyst** | Primary End User | Fast, responsive web portal to create, search, update, and resolve IT assets and service tickets. |
| **Cloud Solutions Architect** | System Designer | Well-Architected separation of concerns, clear documentation, verifiable security boundaries, and transparent cost modeling. |
| **DevOps / Platform Engineer** | Infrastructure Operator | Modular Terraform, automated validation/security scanning on PRs, keyless OIDC deployments, and safe cleanup scripts. |
| **Cloud Security Auditor** | Governance & Compliance | CloudTrail audit trails, least-privilege IAM, no exposed SSH ports, encrypted data at rest and in transit. |

---

## 4. Functional Requirements

| ID | Requirement | Description |
| :--- | :--- | :--- |
| **FR-01** | **Asset & Ticket Management UI** | Provide a clean, responsive web interface for viewing, creating, updating, and deleting IT asset/service records. |
| **FR-02** | **RESTful Backend API** | Expose structured JSON endpoints under `/api/*` with request validation and graceful HTTP error handling (`400`, `404`, `500`, `503`). |
| **FR-03** | **Persistent Relational Storage** | Store operational records reliably in Amazon RDS PostgreSQL across application restarts and scaling events. |
| **FR-04** | **Health & Readiness Endpoints** | Expose `/api/health` (container liveness for ALB health checks) and `/api/health/db` (live PostgreSQL connectivity check). |
| **FR-05** | **Environment Parity** | Support isolated `dev` and `prod` configurations from the same reusable Terraform modules. |

---

## 5. Non-Functional Requirements (NFRs)

| Category | ID | Requirement | Target (`dev`) | Target (`prod`) |
| :--- | :--- | :--- | :--- | :--- |
| **Availability** | NFR-01 | Service uptime target | Best-effort / Lab sessions | >= 99.9% (Multi-AZ ALB, ASG, Multi-AZ RDS) |
| **Scalability** | NFR-02 | Horizontal compute elasticity | 1–2 EC2 instances | 2–6 EC2 instances (CPU target tracking) |
| **Recovery (RTO)** | NFR-03 | Recovery Time Objective (AZ failure) | ~15 min (IaC rebuild) | ~1–2 min (RDS Multi-AZ auto-failover) |
| **Recovery (RPO)** | NFR-04 | Recovery Point Objective | <= 24 hours (daily snapshot) | Near-zero (synchronous standby) / <= 5 min PITR |
| **Security** | NFR-05 | Administrative access | SSM Session Manager only (no SSH) | SSM Session Manager only (no SSH) |
| **Security** | NFR-06 | Secrets handling | AWS Secrets Manager runtime fetch | AWS Secrets Manager + rotation ready |
| **Auditability** | NFR-07 | API & log retention | 7-day CloudWatch logs; CloudTrail enabled | 30–90-day CloudWatch logs; CloudTrail enabled |
| **Cost Control** | NFR-08 | Configurable cost switches | Single-AZ RDS, optional single NAT GW | Configurable Multi-AZ RDS & HA NAT GWs |

---

## 6. Assumptions & Constraints

1. **No AWS Free Tier Assumption:** All cost budgets assume standard `us-east-1` on-demand AWS pricing.
2. **Manual Deployment Approval:** Neither developers nor CI/CD pipelines may execute `terraform apply` without explicit human authorization.
3. **Custom Domain Optionality:** A custom domain and ACM certificate are supported via Terraform variables for production end-to-end TLS, but are not mandatory for a learner portfolio deployment using CloudFront's default `*.cloudfront.net` domain.
4. **Portfolio Scope:** Authentication/SSO (e.g., Cognito/Okta) for end-user login is documented as a future Phase 11+ enhancement so core three-tier infrastructure, networking, database, CDN, and IaC security patterns remain clean, testable, and focused.
