terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  # Bootstrap is the only layer with LOCAL state: it creates the S3 bucket
  # every other layer stores its state in. Keep terraform.tfstate from this
  # folder safe (it is gitignored) or re-import the bucket if you lose it.
}

provider "aws" {
  region = var.region

  default_tags {
    tags = local.tags
  }
}
