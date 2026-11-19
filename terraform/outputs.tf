output "vpc_id" {
  description = "ID of the Terraform VPC"
  value       = aws_vpc.tf_vpc.id
}