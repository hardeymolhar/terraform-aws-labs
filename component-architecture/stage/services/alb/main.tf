# stage/services/alb/main.tf
#
# Component: alb. The Application Load Balancer, its listener, the target group
# the cluster registers into, and the listener rule that forwards to it.
#
# Depends on: network (security group, subnets, VPC, server_port).
# Consumed by: webserver-cluster (target_group_arn).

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

# ---------------------------------------------------------------------------
# Cross-component reads
# ---------------------------------------------------------------------------

data "terraform_remote_state" "network" {
  backend = "s3"
  config = {
    bucket = "tfstate-file-layout-931253429525"
    key    = "stage/network/terraform.tfstate"
    region = "eu-north-1"
  }
}

locals {
  server_port = data.terraform_remote_state.network.outputs.server_port
}

# ---------------------------------------------------------------------------
# Load balancer
# ---------------------------------------------------------------------------

resource "aws_lb" "example" {
  name                       = var.alb_name
  internal                   = false
  load_balancer_type         = "application"
  security_groups            = [data.terraform_remote_state.network.outputs.alb_security_group_id]
  subnets                    = data.terraform_remote_state.network.outputs.subnet_ids
  enable_deletion_protection = false
}

# Listens on server_port. Anything that matches no rule gets a 404.
resource "aws_lb_listener" "example" {
  load_balancer_arn = aws_lb.example.arn
  port              = local.server_port
  protocol          = "HTTP"

  default_action {
    type = "fixed-response"
    fixed_response {
      content_type = "text/plain"
      message_body = "404: Page not found"
      status_code  = "404"
    }
  }
}

resource "aws_lb_target_group" "example" {
  name     = var.target_group_name
  port     = local.server_port
  protocol = "HTTP"
  vpc_id   = data.terraform_remote_state.network.outputs.vpc_id

  health_check {
    path                = "/"
    interval            = 30
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 2
    matcher             = "200-399"
  }
}

resource "aws_lb_listener_rule" "example" {
  listener_arn = aws_lb_listener.example.arn
  priority     = 100

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.example.arn
  }

  condition {
    path_pattern {
      values = ["*"]
    }
  }
}
