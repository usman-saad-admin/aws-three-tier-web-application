# Terraform Environments (Pointer)

All Terraform environment root configurations are consolidated under [`terraform/environments/`](../terraform/environments/) alongside `terraform/bootstrap/` and `terraform/modules/` to prevent duplicate Terraform code:

- [`terraform/environments/dev/`](../terraform/environments/dev/) — Cost-optimized development stack (1 shared NAT Gateway, 7-day `REJECT` VPC Flow Logs, Single-AZ RDS in Phase 3.6).
- [`terraform/environments/prod/`](../terraform/environments/prod/) — High-availability production stack (Multi-AZ NAT Gateways, 30-day `ALL` VPC Flow Logs, Multi-AZ RDS in Phase 3.6).
