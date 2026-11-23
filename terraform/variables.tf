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

variable "my_ip_cidr" {
  description = "My public IP in CIDR form, allowed to reach the app"
  type        = string
}
variable "image_tag" {
  description = "Image tag to run from ECR"
  type        = string
  default     = "v1"
}
variable "key_name" {
  description = "Existing EC2 key pair used for SSH to the bastion"
  type        = string
}
variable "enable_bastion" {
  description = "Create the temporary bastion host (only needed to load the database)"
  type        = bool
  default     = false
}

variable "db_snapshot_identifier" {
  description = "If set, restore the database from this snapshot instead of creating an empty one"
  type        = string
  default     = null
}

variable "app_db_password" {
  description = "Existing appuser password to store in the app secret (used when restoring a snapshot). If not set, a random one is generated."
  type        = string
  default     = null
  sensitive   = true
  ephemeral   = true
}