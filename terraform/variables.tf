variable "region" {
  description = "Primary AWS region"
  type        = string
  default     = "us-west-2"
}

variable "vpc_cidr" {
  description = "IP range for the Terraform VPC"
  type        = string
  default     = "10.20.0.0/16"
}