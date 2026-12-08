# global/s3/main.tf
#
# Creates the S3 bucket that holds remote state for every other root module in
# this layout. Deployed first, changed rarely, and kept in its own state so a
# mistake in a service folder can never touch it.
#
# Chicken-and-egg: this folder's own state starts out LOCAL (terraform.tfstate
# in this directory) because the bucket does not exist yet. After the first
# apply, uncomment the backend block below and run
#
#   terraform init -migrate-state
#
# to move this folder's state into the bucket it just created.

terraform {
  required_version = "~> 1.12"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }

    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 3.0"
    }
  }

  # Step 2 (after the first apply): uncomment, then `terraform init -migrate-state`.
  # Backend blocks cannot use variables or data sources, so the bucket name is
  # spelled out. It must match the name the resource below produces.
  #
  # backend "s3" {
  #   bucket       = "tfstate-file-layout-931253429525"
  #   key          = "global/s3/terraform.tfstate"
  #   region       = "eu-north-1"
  #   encrypt      = true
  #   use_lockfile = true # S3-native locking (Terraform >= 1.10). No DynamoDB table needed.
  # }
}

locals {
  region        = "eu-north-1"
  bucket_prefix = "tfstate-file-layout"
}


# Commented out for teardown: state was migrated back to local so the bucket
# could be destroyed. Uncomment and run `terraform init -migrate-state` after
# the next first apply (see the bootstrap note at the top of this file).
# terraform {
#     backend "s3" {
#         bucket         = "tfstate-file-layout-931253429525"
#         key            = "global/s3/terraform.tfstate"
#         region         = "eu-north-1"
#         # workspace_key_prefix = "workspaces"
#         encrypt        = true
#         use_lockfile   = true
#     }
# }


provider "aws" {
  region = local.region
}

data "aws_caller_identity" "current" {}

resource "aws_s3_bucket" "terraform_state" {
  bucket = "${local.bucket_prefix}-${data.aws_caller_identity.current.account_id}"

  # Throwaway lab setting so `terraform destroy` can remove a non-empty bucket.
  # In production set this to false and add:
  #   lifecycle { prevent_destroy = true }
  force_destroy = true
}

# Keep every version of every state file, so a bad apply can be rolled back.
resource "aws_s3_bucket_versioning" "enabled" {
  bucket = aws_s3_bucket.terraform_state.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "default" {
  bucket = aws_s3_bucket.terraform_state.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "public_access" {
  bucket                  = aws_s3_bucket.terraform_state.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}
