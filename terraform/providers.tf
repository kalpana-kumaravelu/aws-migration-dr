provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project   = "aws-migration-dr"
      ManagedBy = "terraform"
    }
  }
}