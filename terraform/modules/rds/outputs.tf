output "db_instance_id" {
  description = "RDS PostgreSQL DB instance identifier."
  value       = aws_db_instance.postgres.identifier
}

output "db_instance_arn" {
  description = "ARN of the RDS PostgreSQL instance."
  value       = aws_db_instance.postgres.arn
}

output "db_endpoint" {
  description = "Connection endpoint (host:port) of the RDS PostgreSQL instance."
  value       = aws_db_instance.postgres.endpoint
}

output "db_address" {
  description = "Hostname of the RDS PostgreSQL instance."
  value       = aws_db_instance.postgres.address
}

output "db_port" {
  description = "TCP port of the RDS PostgreSQL instance."
  value       = aws_db_instance.postgres.port
}

output "db_name" {
  description = "Initial PostgreSQL database name."
  value       = aws_db_instance.postgres.db_name
}

output "db_master_user_secret_arn" {
  description = "ARN of the AWS Secrets Manager secret managing the RDS master credentials."
  value       = aws_db_instance.postgres.master_user_secret[0].secret_arn
}

output "db_subnet_group_name" {
  description = "Name of the isolated RDS DB Subnet Group."
  value       = aws_db_subnet_group.main.name
}
