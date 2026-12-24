terraform {
  required_version = ">= 1.10.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.80"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }

  # Partial S3 backend configuration: supply bucket, key, region, encrypt, and
  # use_lockfile = true via: terraform init -backend-config=backend.hcl
  # Never hardcode AWS account IDs inside committed backend blocks.
  backend "s3" {}
}
