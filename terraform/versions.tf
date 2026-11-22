terraform {
  required_version = ">= 1.11.0"
  backend "s3" {
    bucket       = "kalpana-aws-migration-dr-tfstate"
    key          = "terraform/terraform.tfstate"
    region       = "us-west-2"
    use_lockfile = true
  }

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.23"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.7"
    }
  }
}