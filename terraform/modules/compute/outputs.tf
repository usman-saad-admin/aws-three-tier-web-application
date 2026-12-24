output "launch_template_id" {
  description = "ID of the EC2 Launch Template."
  value       = aws_launch_template.app.id
}

output "launch_template_latest_version" {
  description = "Latest version number of the EC2 Launch Template."
  value       = aws_launch_template.app.latest_version
}

output "asg_name" {
  description = "Name of the Auto Scaling Group."
  value       = aws_autoscaling_group.app.name
}

output "asg_arn" {
  description = "ARN of the Auto Scaling Group."
  value       = aws_autoscaling_group.app.arn
}

output "ami_id" {
  description = "Resolved Amazon Linux 2023 AMI ID."
  value       = data.aws_ssm_parameter.al2023_ami.value
}

output "app_log_group_name" {
  description = "CloudWatch Log Group name receiving Docker FastAPI container logs."
  value       = aws_cloudwatch_log_group.app.name
}

output "app_log_group_arn" {
  description = "CloudWatch Log Group ARN for least-privilege EC2 IAM scoping."
  value       = aws_cloudwatch_log_group.app.arn
}
