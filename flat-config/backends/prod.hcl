# Partial backend configuration for the S3 backend in ../backend.tf.
#
# This file holds ONLY the values left out of the backend block. It has no
# `terraform {}` or `backend "s3" {}` wrapper: just key = value pairs.
# Terraform merges these values into the backend block at init time:
#
#   terraform init -backend-config=backends/lab.hcl
#
# Values here can't use variables, locals or functions either. They are plain
# literals. To switch environments, make another file (staging.hcl, prod.hcl)
# with different values and run:
#
#   terraform init -reconfigure -backend-config=backends/staging.hcl

# S3 bucket that holds the state. Must exist before `terraform init`.
# The account ID makes the name unique. Update it when the lab account changes.
bucket = "emma-tfstate-210265990613"

workspace_key_prefix = "workspaces"

# Name of the state object inside the bucket. The slashes only group objects
# into "folders" in the console. Use a different key per environment.
key = "prod/prod.tfstate"

# Region the bucket lives in.
region = "us-east-1"
