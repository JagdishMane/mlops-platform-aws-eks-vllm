terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.59"
    }
  }

  # Partial configuration: bucket/region come from infra/backend.hcl and the
  # key from the Makefile (layers/<layer>/terraform.tfstate).
  backend "s3" {}
}

provider "aws" {
  region = var.region

  default_tags {
    tags = local.tags
  }
}
