# Reusable Terraform Modules (Pointer)

All reusable Terraform modules are consolidated under [`terraform/modules/`](../terraform/modules/) to keep bootstrap, modules, and environment stacks under a single `terraform/` IaC root without duplication:

- [`terraform/modules/networking/`](../terraform/modules/networking/) — Phase 3.2 (VPC, 6 subnets across 2 AZs, IGW, configurable NAT Gateways + EIPs, S3 Gateway Endpoint, VPC Flow Logs, Default SG lockdown).
- [`terraform/modules/security/`](../terraform/modules/security/) — Phase 3.3 (Tiered Security Groups via standalone rules, CloudFront 55-rule quota guard, EC2 SSM IAM Role & Profile, optional KMS CMK).
- [`terraform/modules/alb/`](../terraform/modules/alb/) — Phase 3.4 (Internet-facing ALB, Target Group `/api/health`, `X-Origin-Verify` anti-bypass enforcement, optional ACM HTTPS listener).
- [`terraform/modules/compute/`](../terraform/modules/compute/) — Phase 3.5 (AL2023 SSM AMI + Docker Launch Template, IMDSv2 hop limit 2, encrypted gp3 EBS, ASG, CPU Target Tracking, App CloudWatch Log Group).
- [`terraform/modules/rds/`](../terraform/modules/rds/) — Phase 3.6 (Isolated DB Subnet Group, PostgreSQL 16 `rds.force_ssl = 1`, encrypted gp3, RDS-managed Secrets Manager, Single-AZ/Multi-AZ toggle).
- [`terraform/modules/storage-cdn/`](../terraform/modules/storage-cdn/) — Phase 3.7 (Separate private S3 static & backend artifact buckets, CloudFront OAC, multi-origin `/*` + `/api/*`, Managed Security Headers).
- [`terraform/modules/monitoring/`](../terraform/modules/monitoring/) — Phase 3.9 (6 CloudWatch Alarms, encrypted SNS alerts topic, AWS CloudTrail + encrypted audit S3 bucket with lifecycle rules).
