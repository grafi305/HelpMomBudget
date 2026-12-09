provider "aws" {
  region = var.region

  # Every resource gets these tags, so it's easy to see what belongs to this
  # project (and what it costs) in the console and in Cost Explorer.
  default_tags {
    tags = {
      Project     = "HelpMomBudget"
      Environment = var.environment
      ManagedBy   = "Terraform"
    }
  }
}
