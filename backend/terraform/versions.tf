# Terraform and provider versions, and where Terraform keeps its state.

terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.7"
    }
  }

  # State lives in the S3 bucket made by ./bootstrap, not on this PC.
  # use_lockfile stops two people (or a person and the pipeline) from
  # changing the same infrastructure at the same time.
  backend "s3" {
    bucket       = "helpmombudget-tfstate-985950390779"
    key          = "helpmombudget/dev/terraform.tfstate"
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true
  }
}
