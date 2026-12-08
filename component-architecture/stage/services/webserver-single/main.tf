# stage/services/webserver-single/main.tf
#
# Component: webserver-single. One standalone EC2 instance running busybox
# httpd, reached directly on its public IP (not through the ALB).
#
# Depends on: network (security group), ssh-key (key_name), mysql (address and
# port shown on the page).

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

data "terraform_remote_state" "ssh_key" {
  backend = "s3"
  config = {
    bucket = "tfstate-file-layout-931253429525"
    key    = "stage/ssh-key/terraform.tfstate"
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

  # busybox.net does not answer AWS eu-north-1 addresses, so the binary is
  # downloaded on this machine and pushed to the instance over SSH.
  busybox_url        = "https://busybox.net/downloads/binaries/1.35.0-x86_64-linux-musl/busybox"
  busybox_local_path = "/tmp/busybox"

  # Same script as webserver-cluster/user-data.sh. Duplicated on purpose:
  # without modules, each component is self-contained.
  user_data = templatefile("${path.module}/user-data.sh", {
    server_port = local.server_port
    db_address  = data.terraform_remote_state.mysql.outputs.address
    db_port     = data.terraform_remote_state.mysql.outputs.port
  })
}

# ---------------------------------------------------------------------------
# busybox: download on this machine
# ---------------------------------------------------------------------------

# Runs curl on the Mac, not on the instance. The file check fails the apply
# here if the download is not a Linux x86-64 executable (an HTML error page,
# a macOS build, an ARM build), instead of failing later on the instance.
resource "terraform_data" "busybox" {
  triggers_replace = [local.busybox_url]

  provisioner "local-exec" {
    command = <<-EOT
      set -e
      curl -fsSL -o "$BUSYBOX_PATH" "$BUSYBOX_URL"
      file "$BUSYBOX_PATH" | grep -q 'ELF 64-bit.*x86-64'
    EOT
    environment = {
      BUSYBOX_URL  = local.busybox_url
      BUSYBOX_PATH = local.busybox_local_path
    }
  }
}

# ---------------------------------------------------------------------------
# Instance
# ---------------------------------------------------------------------------

resource "aws_instance" "example" {
  # The local file must exist before the file provisioner below runs
  depends_on = [terraform_data.busybox]

  ami                    = data.aws_ami.al2023.id
  instance_type          = var.instance_type
  key_name               = data.terraform_remote_state.ssh_key.outputs.key_name
  vpc_security_group_ids = [data.terraform_remote_state.network.outputs.instance_security_group_id]

  # aws_instance takes plain text (launch templates need base64)
  user_data = local.user_data

  # user_data only runs on first boot, so a changed script needs a new instance
  user_data_replace_on_change = true

  tags = {
    Name = var.instance_name
  }

  # SSH from this machine. Needs the Mac's IP inside ssh_allowed_cidrs in
  # stage/network/terraform.tfvars, or the provisioners time out.
  connection {
    type        = "ssh"
    user        = "ec2-user"
    host        = self.public_ip
    private_key = file(data.terraform_remote_state.ssh_key.outputs.key_path)
    timeout     = "5m"
  }

  # Push busybox. user-data is already running by the time SSH answers, and it
  # waits for /tmp/busybox. Upload under a temporary name, then rename: mv on
  # the same filesystem is atomic, so the script never sees a half-copied file.
  provisioner "file" {
    source      = local.busybox_local_path
    destination = "/tmp/busybox.part"
  }

  provisioner "remote-exec" {
    inline = ["mv /tmp/busybox.part /tmp/busybox"]
  }

  lifecycle {
    create_before_destroy = true

    # Provisioners only run on create, so a new busybox version needs a new
    # instance to be pushed again.
    replace_triggered_by = [terraform_data.busybox]
  }
}
