output "vpc_id" {
  description = "ID of the Terraform VPC"
  value       = aws_vpc.tf_vpc.id
}
output "db_endpoint" {
  description = "Hostname of the database"
  value       = aws_db_instance.db.address
}

output "db_secret_arn" {
  description = "Secrets Manager secret that holds the admin password (empty when restoring from a snapshot)"
  value       = length(aws_db_instance.db.master_user_secret) > 0 ? aws_db_instance.db.master_user_secret[0].secret_arn : null
}

output "ecr_repository_url" {
  description = "URL used to push and pull the app image"
  value       = aws_ecr_repository.app.repository_url
}

output "public_subnet_id" {
  description = "Subnet for running the Fargate task"
  value       = aws_subnet.public_app.id
}

output "app_security_group_id" {
  description = "Security group for the Fargate task"
  value       = aws_security_group.app.id
}

output "ecs_cluster_name" {
  description = "ECS cluster name"
  value       = aws_ecs_cluster.main.name
}
output "bastion_public_ip" {
  description = "Public IP of the temporary bastion (empty when it is off)"
  value       = var.enable_bastion ? aws_instance.bastion[0].public_ip : null
}