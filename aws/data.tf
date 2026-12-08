# AMI lookups via ec2:DescribeImages. The sandbox denies ssm:GetParameter, so
# the SSM public parameters can't be used. Each block searches the publisher's
# images by name and keeps the newest one.

# AZs in the provider's region, for the Auto Scaling group. All six us-east-1
# AZs offer t2.micro.
data "aws_availability_zones" "available" {
  state = "available"
}

# Amazon Linux 2023, x86_64 (matches t2.micro / t3.micro)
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



# Windows Server 2022, English, Full (with desktop experience)
data "aws_ami" "windows_2022" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["Windows_Server-2022-English-Full-Base-*"]
  }

  filter {
    name   = "state"
    values = ["available"]
  }
}

# Ubuntu 24.04 LTS (Noble), published by Canonical (account 099720109477)
data "aws_ami" "ubuntu_2404" {
  most_recent = true
  owners      = ["099720109477"]

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }

  filter {
    name   = "state"
    values = ["available"]
  }
}

# Account ID of the credentials in use, for the globally unique bucket name
data "aws_caller_identity" "current" {}


data "aws_vpc" "default" {
  default = true
}

data "aws_subnets" "default" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.default.id]
  }
}

