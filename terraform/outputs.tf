output "vpc_id" {
  description = "ID of the Terraform VPC"
  value       = aws_vpc.tf_vpc.id
}
output "db_endpoint" {
  description = "Hostname of the database"
  value       = aws_db_instance.db.address
}

output "db_secret_arn" {
  description = "Secrets Manager secret that holds the admin password"
  value       = aws_db_instance.db.master_user_secret[0].secret_arn
}
output "ecr_repository_url" {
  description = "URL used to push and pull the app image"
  value       = aws_ecr_repository.app.repository_url
}