output "vpc_id" {
  description = "ID of the custom VPC."
  value       = aws_vpc.main.id
}

output "vpc_arn" {
  description = "ARN of the custom VPC."
  value       = aws_vpc.main.arn
}

output "vpc_cidr_block" {
  description = "IPv4 CIDR block of the custom VPC."
  value       = aws_vpc.main.cidr_block
}

output "availability_zones" {
  description = "List of Availability Zones used across the three subnet tiers."
  value       = local.azs
}

output "internet_gateway_id" {
  description = "ID of the Internet Gateway attached to the VPC."
  value       = aws_internet_gateway.main.id
}

output "public_subnet_ids" {
  description = "IDs of the two public subnets (ALB and optional NAT Gateways)."
  value       = aws_subnet.public[*].id
}

output "private_app_subnet_ids" {
  description = "IDs of the two private application subnets (EC2 Auto Scaling Group)."
  value       = aws_subnet.private_app[*].id
}

output "private_db_subnet_ids" {
  description = "IDs of the two isolated database subnets (Amazon RDS)."
  value       = aws_subnet.private_db[*].id
}

output "public_route_table_id" {
  description = "ID of the public route table."
  value       = aws_route_table.public.id
}

output "private_app_route_table_ids" {
  description = "IDs of the per-AZ private application route tables."
  value       = aws_route_table.private_app[*].id
}

output "private_db_route_table_id" {
  description = "ID of the isolated database route table (no internet route)."
  value       = aws_route_table.private_db.id
}

output "nat_gateway_ids" {
  description = "IDs of provisioned NAT Gateways (empty list when enable_nat_gateway is false)."
  value       = aws_nat_gateway.main[*].id
}

output "nat_gateway_public_ips" {
  description = "Elastic IP addresses allocated to NAT Gateways (empty list when enable_nat_gateway is false)."
  value       = aws_eip.nat[*].public_ip
}

output "s3_gateway_endpoint_id" {
  description = "ID of the free S3 Gateway VPC Endpoint (null when disabled)."
  value       = var.enable_s3_gateway_endpoint ? aws_vpc_endpoint.s3[0].id : null
}

output "vpc_flow_log_id" {
  description = "ID of the VPC Flow Log resource (null when disabled)."
  value       = var.enable_flow_logs ? aws_flow_log.vpc[0].id : null
}

output "vpc_flow_log_group_name" {
  description = "CloudWatch Log Group name receiving VPC Flow Logs (null when disabled)."
  value       = var.enable_flow_logs ? aws_cloudwatch_log_group.vpc_flow_logs[0].name : null
}
