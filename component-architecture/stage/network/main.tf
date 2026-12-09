# stage/network/main.tf
#
# Component: network. Owns the two security groups and looks up the default
# VPC, its subnets and the region's availability zones. Depends on nothing, so
# it is deployed right after global/s3.
#
# Both security groups live here rather than with the ALB or the instances:
# the instance group's "httpd from ALB" rule references the ALB group, and the
# instance group is attached by both webserver-cluster and webserver-single.
# Keeping the pair in one state keeps that cross-reference inside one graph
# and gives every consumer a single place to read from.

terraform {
  required_version = "~> 1.12"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    http = {
      source  = "hashicorp/http"
      version = "~> 3.4"
    }
  }
}

provider "aws" {
  region = var.aws_region
}

# ---------------------------------------------------------------------------
# Read-only lookups
# ---------------------------------------------------------------------------

data "aws_vpc" "default" {
  default = true
}

data "aws_subnets" "default" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.default.id]
  }
}

data "aws_availability_zones" "available" {
  state = "available"
}

# Public IP of the machine running Terraform, read on every plan. The ISP
# rotates egress IPs, so a hard-coded CIDR goes stale between deployments.
data "http" "client_ip" {
  url = "https://api.ipify.org"

  lifecycle {
    postcondition {
      condition     = self.status_code == 200 && can(cidrhost("${chomp(self.response_body)}/32", 0))
      error_message = "Could not read this machine's public IPv4 address from api.ipify.org."
    }
  }
}

locals {
  client_cidr = "${chomp(data.http.client_ip.response_body)}/32"

  # Detected IP plus any fixed CIDRs from terraform.tfvars.
  allowed_cidrs = distinct(concat(var.ssh_allowed_cidrs, [local.client_cidr]))

  # SSH-only CIDRs, minus any already allowed above: AWS rejects a duplicate
  # rule (InvalidPermission.Duplicate), e.g. when the detected IP is also listed.
  ssh_only_cidrs = sort(tolist(setsubtract(var.ssh_extra_cidrs, local.allowed_cidrs)))
}

# ---------------------------------------------------------------------------
# Security groups
# ---------------------------------------------------------------------------

# ALB: open to clients
resource "aws_security_group" "alb" {
  name        = var.alb_security_group_name
  description = "Load balancer: HTTP from clients"
  vpc_id      = data.aws_vpc.default.id

  ingress {
    description = "HTTP from clients"
    from_port   = var.server_port
    to_port     = var.server_port
    protocol    = "tcp"
    cidr_blocks = local.allowed_cidrs # or ["0.0.0.0/0"] for public
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

# Instances: SSH from the allowed CIDRs; httpd from the ALB (cluster) and from
# the allowed CIDRs (standalone instance, which is reached directly).
resource "aws_security_group" "ssh" {
  name        = var.instance_security_group_name
  description = "Allow SSH"
  vpc_id      = data.aws_vpc.default.id

  ingress {
    description = "SSH"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = local.allowed_cidrs
  }

  # Only created when there is at least one SSH-only CIDR left.
  dynamic "ingress" {
    for_each = length(local.ssh_only_cidrs) > 0 ? [1] : []
    content {
      description = "SSH from individual hosts"
      from_port   = 22
      to_port     = 22
      protocol    = "tcp"
      cidr_blocks = local.ssh_only_cidrs
    }
  }

  ingress {
    description     = "busybox httpd"
    from_port       = var.server_port
    to_port         = var.server_port
    protocol        = "tcp"
    security_groups = [aws_security_group.alb.id]
  }

  ingress {
    description = "EC2 Standalone httpd"
    from_port   = var.server_port
    to_port     = var.server_port
    protocol    = "tcp"
    cidr_blocks = local.allowed_cidrs
  }

  # Allow all outbound requests (package downloads etc.)
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}
