# stage/ssh-key/main.tf
#
# Component: ssh-key. Creates one EC2 key pair and saves the private key under
# ~/.ssh/aws/. Shared by webserver-cluster and webserver-single, and kept in
# its own state so a rebuild of either compute component never regenerates
# the key.
#
# The sandbox denies ec2:ImportKeyPair, which is all aws_key_pair can do (it
# uploads a local .pub). CreateKeyPair is allowed, so Terraform runs it through
# the AWS CLI instead: AWS generates the key and returns the private key once.
#
# The local-exec inherits Terraform's environment, so AWS_PROFILE (or static
# credentials) must be set in the shell that runs apply/destroy.

terraform {
  required_version = "~> 1.12"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = var.aws_region
}

data "aws_caller_identity" "current" {}

locals {
  # The account ID in the name ties the key to this account: a new account
  # gets a new key on the next apply.
  key_name = "${var.key_pair_name_prefix}-${data.aws_caller_identity.current.account_id}"
  key_path = pathexpand("~/.ssh/aws/${local.key_name}.pem")
}

resource "terraform_data" "key_pair" {
  # A different name or region creates a new key
  triggers_replace = [local.key_name, var.aws_region]

  # Saved in state so the destroy step below can read it through self
  input = {
    name   = local.key_name
    region = var.aws_region
    path   = local.key_path
  }

  # Create: remove any leftover key with this name, then create and save it
  # with 400 permissions so SSH accepts it.
  provisioner "local-exec" {
    command = <<-EOT
      set -e
      mkdir -p "$(dirname "$KEY_PATH")"
      aws ec2 delete-key-pair --region "$REGION" --key-name "$KEY_NAME" >/dev/null 2>&1 || true
      rm -f "$KEY_PATH"
      aws ec2 create-key-pair --region "$REGION" --key-name "$KEY_NAME" \
        --key-type ed25519 --query KeyMaterial --output text > "$KEY_PATH"
      chmod 400 "$KEY_PATH"
    EOT
    environment = {
      KEY_NAME = self.input.name
      REGION   = self.input.region
      KEY_PATH = self.input.path
    }
  }

  # Destroy: delete the key in AWS and the local file
  provisioner "local-exec" {
    when    = destroy
    command = "aws ec2 delete-key-pair --region \"$REGION\" --key-name \"$KEY_NAME\" || true; rm -f \"$KEY_PATH\""
    environment = {
      KEY_NAME = self.input.name
      REGION   = self.input.region
      KEY_PATH = self.input.path
    }
  }
}
