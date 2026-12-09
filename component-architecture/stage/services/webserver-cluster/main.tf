# stage/services/webserver-cluster/main.tf
#
# Component: webserver-cluster. A launch template and the Auto Scaling group
# that registers into the ALB's target group. Nothing else lives here: the
# security groups are in network, the load balancer in alb, the key pair in
# ssh-key, the database in mysql.
#
# Depends on: network, ssh-key, alb, mysql. Deploy those first.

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
# Cross-component reads. Only each producer's declared outputs are visible.
# ---------------------------------------------------------------------------

data "terraform_remote_state" "network" {
  backend = "s3"
  config = {
    bucket = "tfstate-file-layout-931253429525"
    key    = "stage/network/terraform.tfstate"
    region = "eu-north-1"
  }
}

data "terraform_remote_state" "ssh_key" {
  backend = "s3"
  config = {
    bucket = "tfstate-file-layout-931253429525"
    key    = "stage/ssh-key/terraform.tfstate"
    region = "eu-north-1"
  }
}

data "terraform_remote_state" "alb" {
  backend = "s3"
  config = {
    bucket = "tfstate-file-layout-931253429525"
    key    = "stage/services/alb/terraform.tfstate"
    region = "eu-north-1"
  }
}

data "terraform_remote_state" "mysql" {
  backend = "s3"
  config = {
    bucket = "tfstate-file-layout-931253429525"
    key    = "stage/data-stores/mysql/terraform.tfstate"
    region = "eu-north-1"
  }
}

# Amazon Linux 2023, x86_64. Searched by name because the sandbox denies
# ssm:GetParameter, so the SSM public AMI parameters can't be used.
data "aws_ami" "al2023" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023*-kernel-6.1-x86_64"]
  }

  filter {
    name   = "state"
    values = ["available"]
  }
}

locals {
  server_port = data.terraform_remote_state.network.outputs.server_port

  # Same page as webserver-single/user-data.sh, but served by python3 instead
  # of busybox: instances the ASG launches later get no file pushed by Terraform.
  user_data = templatefile("${path.module}/user-data.sh", {
    server_port = local.server_port
    db_address  = data.terraform_remote_state.mysql.outputs.address
    db_port     = data.terraform_remote_state.mysql.outputs.port
  })
}

# ---------------------------------------------------------------------------
# Launch template + Auto Scaling group
# ---------------------------------------------------------------------------

# Blueprint for the Auto Scaling group's instances: same AMI, size, key,
# security group and boot script as the standalone instance.
resource "aws_launch_template" "example" {
  name_prefix            = var.launch_template_name_prefix
  image_id               = data.aws_ami.al2023.id
  instance_type          = var.instance_type
  key_name               = data.terraform_remote_state.ssh_key.outputs.key_name
  vpc_security_group_ids = [data.terraform_remote_state.network.outputs.instance_security_group_id]

  # aws_instance takes plain text; launch templates need base64
  user_data = base64encode(local.user_data)

  # The ASG points at this template, so build the replacement first
  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_autoscaling_group" "example" {
  name_prefix         = var.asg_name_prefix
  vpc_zone_identifier = data.terraform_remote_state.network.outputs.subnet_ids
  target_group_arns   = [data.terraform_remote_state.alb.outputs.target_group_arn]
  health_check_type   = "ELB"

  launch_template {
    id      = aws_launch_template.example.id
    version = aws_launch_template.example.latest_version
  }

  min_size = var.min_size
  max_size = var.max_size

  tag {
    key                 = "Name"
    value               = var.asg_instance_name
    propagate_at_launch = true
  }
}
