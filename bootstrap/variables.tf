variable "github_owner" {
  description = "GitHub username that owns the repo"
  type        = string
  default     = "kalpana-kumaravelu"
}

variable "github_repo" {
  description = "GitHub repository name"
  type        = string
  default     = "aws-migration-dr"
}
variable "github_owner_id" {
  description = "Numeric GitHub account ID (appears in the OIDC sub claim)"
  type        = string
  default     = "318460977"
}

variable "github_repo_id" {
  description = "Numeric GitHub repository ID (appears in the OIDC sub claim)"
  type        = string
  default     = "1463548685"
}