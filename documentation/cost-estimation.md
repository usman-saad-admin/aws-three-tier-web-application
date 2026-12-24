# AWS Cost Estimation & Optimization Guide

**Project:** CloudTrack — Enterprise AWS Three-Tier Web Application
**Pricing Region:** `us-east-1` (N. Virginia)
**Pricing Basis:** Standard On-Demand AWS Pricing *(Assumes **NO** AWS Free Tier eligibility — all costs calculated from dollar zero)*

> **CRITICAL LEARNER WARNING:** Several core AWS services in a three-tier architecture charge **per provisioned hour even when receiving zero traffic** (idle charges). Always review this breakdown before running `terraform apply`, and follow [cleanup-guide.md](cleanup-guide.md) immediately after finishing testing sessions.

---

## 1. Unit Pricing Reference (`us-east-1` On-Demand)

| Resource | Billing Metric | Approx. Unit Rate (USD) | Charges While Idle? |
| :--- | :--- | :--- | :---: |
| **NAT Gateway** | Provisioned hour + Data processed | `$0.045 / hr` + `$0.045 / GB` | **YES** (Highest idle cost) |
| **Application Load Balancer (ALB)** | Provisioned hour + LCU usage | `$0.0225 / hr` + `$0.008 / LCU-hr` | **YES** |
| **Amazon RDS (`db.t4g.micro` Single-AZ)** | Provisioned hour | `$0.016 / hr` | **YES** |
| **Amazon RDS (`db.t4g.small` Multi-AZ)** | Provisioned hour (2× Single-AZ) | `$0.064 / hr` | **YES** |
| **RDS Storage (`gp3`)** | Provisioned GB-month | `$0.115 / GB-mo` (Single-AZ) / `$0.23 / GB-mo` (Multi-AZ) | **YES** |
| **EC2 (`t3.micro`)** | Running instance hour | `$0.0104 / hr` | **YES** |
| **EC2 (`t3.small`)** | Running instance hour | `$0.0208 / hr` | **YES** |
| **EBS Storage (`gp3`)** | Provisioned GB-month | `$0.08 / GB-mo` | **YES** |
| **Public IPv4 Address** *(AWS charge since Feb 2024)* | Per in-use/idle public IPv4 hour | `$0.005 / hr` (`~$3.65 / mo` each) | **YES** (ALB nodes + NAT EIPs) |
| **AWS Secrets Manager** | Per secret per month + API calls | `$0.40 / secret / mo` + `$0.05 / 10k calls` | **YES** |
| **S3 Gateway VPC Endpoint** | Provisioned hour & data | **`$0.00` (FREE)** | **NO** |
| **Interface VPC Endpoint (PrivateLink)** *(Optional)* | Per endpoint per AZ hour + data | `$0.01 / hr / AZ` + `$0.01 / GB` | **YES** |
| **CloudWatch Alarms (Standard)** | Per alarm metric per month | `$0.10 / alarm / mo` | **YES** |
| **CloudWatch Logs** | Data ingested + stored | `$0.50 / GB` ingest + `$0.03 / GB-mo` storage | Usage-based |
| **Amazon S3 Standard** | Storage + requests | `$0.023 / GB-mo` | Negligible (< $0.05/mo) |
| **Amazon CloudFront** | Data transfer out + HTTPS requests | `$0.085 / GB` + `$0.01 / 10k req` | Usage-based |
| **AWS CloudTrail (1st Management Trail)** | First trail to S3 | `$0.00` trail fee *(S3 storage applies)* | Negligible |

*(Note: 1 month = 730 hours. Verify current AWS pricing via the AWS Pricing Calculator before long-running deployments.)*

---

## 2. Detailed Scenario Cost Calculations (Hourly, Lab Session & Monthly)

### Scenario A: Development — Short Learning / Portfolio Demo Session (Recommended for Learners)
**Configuration:** `enable_nat_gateway = true`, `single_nat_gateway = true`, 1× `t3.micro` EC2 (8 GB gp3), `db.t4g.micro` Single-AZ RDS (20 GB gp3), 1 ALB (2 public IPv4 nodes), 1 NAT EIP (1 public IPv4), 1 Secrets Manager secret, 6 CloudWatch Alarms, ~0.5 GB total test traffic/logs.

| Component | Hourly Rate | 3-Hour Lab Session | 8-Hour Workday | Full Month (730 hrs) |
| :--- | :---: | :---: | :---: | :---: |
| **1× NAT Gateway** (hourly + 0.5 GB data) | `$0.0450` | `$0.158` | `$0.383` | `$32.87` |
| **1× Application Load Balancer** (hourly + ~0.2 LCU) | `$0.0241` | `$0.072` | `$0.193` | `$17.59` |
| **1× RDS `db.t4g.micro` Single-AZ** + 20 GB gp3 | `$0.0192` | `$0.058` | `$0.153` | `$13.98` |
| **1× EC2 `t3.micro`** + 8 GB gp3 | `$0.0113` | `$0.034` | `$0.090` | `$8.23` |
| **Public IPv4 Addresses** (2 ALB nodes + 1 NAT EIP = 3 IPs) | `$0.0150` | `$0.045` | `$0.120` | `$10.95` |
| **AWS Secrets Manager** (1 secret, prorated) | `$0.0005` | `$0.002` | `$0.004` | `$0.40` |
| **CloudWatch** (6 alarms + 0.2 GB logs) | `$0.0010` | `$0.003` | `$0.008` | `$0.70` |
| **S3 + CloudFront + CloudTrail** (< 0.5 GB usage) | `$0.0002` | `$0.001` | `$0.002` | `$0.15` |
| **TOTAL (Dev Standard w/ 1 NAT GW)** | **`~$0.116 / hr`** | **`~$0.37`** | **`~$0.95`** | **`~$84.87 / mo`** |

> **Key Takeaway:** Spinning up the full working `dev` stack (including NAT Gateway so SSM, Secrets Manager, CloudWatch, and Docker all work smoothly) for a **3-hour test and screenshot session** and then running `terraform destroy` costs approximately **`$0.37` total**!

---

### Scenario B: Development — Zero-NAT Mode (`enable_nat_gateway = false`)
**Configuration:** Same as Scenario A, but `enable_nat_gateway = false` (removes NAT Gateway hourly cost and 1 NAT EIP).

| Metric | Calculation | Estimated Cost |
| :--- | :--- | :---: |
| **Hourly Cost** | `$0.116 - $0.045 (NAT) - $0.005 (NAT EIP)` | **`~$0.066 / hr`** |
| **3-Hour Lab Session** | `3 hrs × $0.066` | **`~$0.20`** |
| **Full Month (730 hrs)** | `$84.87 - $32.87 - $3.65` | **`~$48.35 / mo`** |

> **Operational Caveat:** With `enable_nat_gateway = false` and `enable_vpc_endpoints = false`, private EC2 instances cannot reach the public internet (Docker Hub / `dnf`) or public AWS APIs (SSM, Secrets Manager, CloudWatch). Use this mode only when validating VPC/network topology or pairing with pre-baked AMIs + VPC Endpoints.

---

### Scenario C: Production — High Availability Multi-AZ Profile
**Configuration:** 2× NAT Gateways (1 per AZ), 1× ALB (avg 1 LCU), 2× `t3.small` EC2 (20 GB gp3 each), 1× `db.t4g.small` **Multi-AZ** RDS (50 GB gp3), 4 Public IPv4s (2 ALB + 2 NAT), 100 GB/mo NAT + CloudFront traffic, 5 GB/mo CloudWatch logs, 10 CloudWatch Alarms.

| Component | Monthly Formula (730 hrs) | Estimated Monthly Cost |
| :--- | :--- | :---: |
| **2× NAT Gateways** + 50 GB egress | `(2 × 730 × $0.045) + (50 × $0.045)` | `$67.95` |
| **1× ALB** (hourly + 1 LCU avg) | `730 × ($0.0225 + $0.008)` | `$22.27` |
| **RDS `db.t4g.small` Multi-AZ** + 50 GB gp3 | `(730 × $0.064) + (50 × $0.23)` | `$58.22` |
| **2× EC2 `t3.small`** + 2× 20 GB gp3 | `(2 × 730 × $0.0208) + (40 × $0.08)` | `$33.57` |
| **Public IPv4 Addresses** (2 ALB + 2 NAT = 4 IPs) | `4 × 730 × $0.005` | `$14.60` |
| **CloudFront** (100 GB data out + 1M HTTPS req) | `(100 × $0.085) + (100 × $0.01)` | `$9.50` |
| **CloudWatch** (10 alarms + 5 GB logs ingested/stored) | `$1.00 + $2.50 + $0.15` | `$3.65` |
| **Secrets Manager + S3 + KMS CMK (1 key)** | `$0.40 + $1.00 + $1.00` | `$2.40` |
| **TOTAL (Prod Multi-AZ 24/7)** | — | **`~$212.16 / mo`** (`~$0.29 / hr`) |

---

## 3. Architectural Cost Analysis: NAT Gateway vs. Interface VPC Endpoints

A classic Solutions Architect design question is: *"Should I remove the NAT Gateway and use Interface VPC Endpoints to save money?"* Let's do the real math for `us-east-1`:

To operate private EC2 instances cleanly with SSM, Secrets Manager, and CloudWatch Logs without a NAT Gateway requires **5 Interface VPC Endpoints**:
1. `ssm`
2. `ssmmessages`
3. `ec2messages`
4. `secretsmanager`
5. `logs`

*(Plus `ecr.api` and `ecr.dkr` = **7 endpoints** if pulling Docker images privately from ECR!)*

| Design Option | Hourly Fixed Cost | Monthly Fixed Cost (730 hrs) | Data Processing Fee | When It Wins |
| :--- | :---: | :---: | :---: | :--- |
| **1× Single NAT Gateway (`dev`)** | `$0.045 / hr` (+ `$0.005` EIP) | **`$36.50 / mo`** | `$0.045 / GB` | **Cheapest for dev/labs** and workloads transferring < ~700 GB/mo to AWS APIs. Also provides `dnf`/Docker internet egress. |
| **5× Interface Endpoints (1 AZ)** | `$0.050 / hr` | `$36.50 / mo` | `$0.010 / GB` | Breaks even on fixed cost, **still lacks internet egress** for OS patches/Docker Hub. |
| **5× Interface Endpoints (2 AZs HA)** | `$0.100 / hr` | `$73.00 / mo` | `$0.010 / GB` | More expensive than 2× NAT Gateways (`$73.00` vs `$73.00` fixed), wins only at high AWS API data volumes (> 200+ GB/mo) or strict zero-internet compliance. |
| **7× Interface Endpoints (2 AZs + ECR)** | `$0.140 / hr` | `$102.20 / mo` | `$0.010 / GB` | Air-gapped regulated enterprise environments (HIPAA/PCI/Gov). |
| **S3 Gateway VPC Endpoint** | **`$0.00 / hr`** | **`$0.00 / mo`** | **`$0.00 / GB`** | **ALWAYS enable!** Saves `$0.045/GB` on all S3 traffic for free. |

---

## 4. Configurable Cost-Control Matrix (Terraform Variables)

Every expensive infrastructure component in this repository will be parameterized so you control spend explicitly:

| Terraform Variable | `dev` Default | `prod` Default | Cost Impact |
| :--- | :---: | :---: | :--- |
| `enable_nat_gateway` | `true` *(toggleable to `false`)* | `true` | Saves `~$36.50/mo` when `false` |
| `single_nat_gateway` | `true` | `false` (1 per AZ) | Saves `~$36.50/mo` vs. Multi-AZ NAT |
| `enable_vpc_endpoints` | `false` | `false` *(optional `true`)* | Avoids `$36–$102/mo` fixed PrivateLink fee |
| `rds_multi_az` | `false` | `true` | Cuts RDS compute & storage cost by **50%** |
| `rds_instance_class` | `db.t4g.micro` | `db.t4g.small` | Saves `~$12–$45/mo` |
| `ec2_instance_type` | `t3.micro` | `t3.small` | Cuts EC2 hourly cost by **50%** |
| `asg_min_size` / `asg_desired_capacity` | `1` / `1` | `2` / `2` | Cuts EC2 cost in half in `dev` |
| `cloudwatch_log_retention_days` | `7` | `30` | Prevents unbounded log storage growth |
| `enable_flow_logs` / `flow_log_traffic_type` | `true` / `REJECT` (7d) | `true` / `ALL` (30d) | Controls CloudWatch Logs ingestion (`$0.50/GB`) |
| `enable_alb_access_logs` | `false` | `true` | Avoids extra S3 write/storage costs in `dev` |
| `enable_cloudtrail` | `true` *(toggleable)* | `true` | First trail is `$0`; lifecycle expires logs |
| `cloudfront_price_class` | `PriceClass_100` | `PriceClass_100` | Avoids higher-cost Asia/South America edge tiers |

---

## 5. Learner Billing Safety Checklist

Before deploying any infrastructure in Phase 8:
1. **Set an AWS Budget Alert** (e.g., `$5` or `$10` monthly forecasted spend alert via email in AWS Billing Console).
2. **Tag All Resources** (`Project = CloudTrack`, `Environment = dev`) so you can verify spend in AWS Cost Explorer.
3. **Time-Box Lab Runs:** Deploy → Run Validation Tests → Capture Portfolio Screenshots → Run `terraform destroy` within the same session.
4. **Verify Zero Leftovers:** Always run the post-destroy verification checks in [cleanup-guide.md](cleanup-guide.md) (especially NAT Gateways, Elastic IPs, ALBs, RDS instances, and EBS volumes).
