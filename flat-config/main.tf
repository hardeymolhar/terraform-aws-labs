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

# AWS resource groups don't contain resources the way Azure's do. A group is a
# saved tag query: it lists every resource in the region tagged
# ResourceGroup = emma-rg. Deleting the group doesn't delete the resources.
# resource "aws_resourcegroups_group" "emma_rg" {
#   name = "emma-rg"
#   # Allowed characters: letters, digits, spaces, _ . - (no apostrophes)
#   description = "Resources for Emmanuel AWS lab"

#   resource_query {
#     query = jsonencode({
#       ResourceTypeFilters = ["AWS::AllSupported"]
#       TagFilters = [
#         {
#           Key    = "ResourceGroup"
#           Values = ["emma-rg"]
#         }
#       ]
#     })
#   }
# }

# Key pair: the sandbox denies ec2:ImportKeyPair, which is all aws_key_pair can
# do (it uploads a local .pub). CreateKeyPair is allowed, so Terraform runs it
# through the AWS CLI instead: AWS generates the key and returns the private
# key once, which is saved to ~/.ssh/aws/.
resource "terraform_data" "key_pair" {
  # A different name (new sandbox) or region creates a new key
  triggers_replace = [local.key_name, var.aws_region]

  # Saved in state so the destroy step below can read it through self
  input = {
    name   = local.key_name
    region = var.aws_region
    path   = local.key_path
  }

  # Create: remove any leftover key with this name, then create and save it
  # dirname only strips the file name and is used to create the ~/.ssh/aws folder if it doesn't exist yet. The
  # key is saved with 400 permissions so SSH will accept it.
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


# ALB: open to clients
resource "aws_security_group" "alb" {
  name = var.alb_security_group_name

  ingress {
    description = "HTTP from clients"
    from_port   = var.server_port
    to_port     = var.server_port
    protocol    = "tcp"
    cidr_blocks = var.ssh_allowed_cidrs # or ["0.0.0.0/0"] for public
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

# Allows SSH in from the given CIDRs only. The default security group blocks
# inbound traffic from outside the VPC.
resource "aws_security_group" "ssh" {
  name        = var.instance_security_group_name
  description = "Allow SSH"

  ingress {
    description = "SSH"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = var.ssh_allowed_cidrs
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
    cidr_blocks = var.ssh_allowed_cidrs
  }

  egress {
    description = "All outbound (package updates etc.)"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = var.ssh_allowed_cidrs
  }

  # Allow all outbound requests
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}



resource "aws_instance" "example" {
  ami                    = data.aws_ami.al2023.id
  instance_type          = "t2.micro"
  key_name               = terraform_data.key_pair.output.name # waits for the key to exist
  vpc_security_group_ids = [aws_security_group.ssh.id]

  user_data = local.web_user_data

  # user_data only runs on first boot, so a changed script needs a new instance
  user_data_replace_on_change = true

  tags = {
    Name = var.instance_name
  }

  lifecycle {

    create_before_destroy = true
  }
}

# Blueprint for the Auto Scaling group's instances: same AMI, size, key,
# security group and boot script as the standalone instances above.
resource "aws_launch_template" "example" {
  name_prefix            = var.launch_template_name_prefix
  image_id               = data.aws_ami.al2023.id
  instance_type          = "t2.micro"
  key_name               = terraform_data.key_pair.output.name
  vpc_security_group_ids = [aws_security_group.ssh.id]

  # aws_instance takes plain text; launch templates need base64
  user_data = base64encode(local.web_user_data)

  # The ASG points at this template, so build the replacement first
  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_autoscaling_group" "example" {
  name_prefix = var.asg_name_prefix
  # The original example's us-east-2 AZs don't exist in us-east-1
  availability_zones = slice(data.aws_availability_zones.available.names, 0, 2)

  target_group_arns = [aws_lb_target_group.example.arn]
  health_check_type = "ELB"

  launch_template {
    id      = aws_launch_template.example.id
    version = aws_launch_template.example.latest_version
  }

  min_size = 2
  max_size = 10

  tag {
    key                 = "Name"
    value               = var.asg_instance_name
    propagate_at_launch = true
  }
}

# S3 bucket to hold Terraform state later (as a remote backend).
# Bucket names are global across all AWS accounts, so the account ID is added
# to make it unique.
resource "aws_s3_bucket" "tfstate" {
  bucket = "${var.state_bucket_name_prefix}-${data.aws_caller_identity.current.account_id}"

  # Terraform refuses to destroy this bucket, so losing state by accident is
  # harder. Remove this block before running terraform destroy.
  lifecycle {
    prevent_destroy = true
  }

}

# Keeps every version of the state file, so an older one can be restored
resource "aws_s3_bucket_versioning" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id

  versioning_configuration {
    status = "Enabled"
  }
}


#
# Default encryption for every object in the state bucket.
# S3 already encrypts new objects with SSE-S3 (AES-256, keys managed by S3), so
# AES256 here doesn't add protection. It writes the setting into code so it is
# reviewed, protected from drift and visible to scanners (Checkov, tfsec).
# SSE-S3 protects data on AWS's disks only: anyone with S3 read access gets the
# state decrypted. To control who can decrypt, with every decrypt logged in
# CloudTrail, switch to a customer-managed KMS key:
#   sse_algorithm      = "aws:kms"
#   kms_master_key_id  = aws_kms_key.tfstate.arn
#   bucket_key_enabled = true   # in the rule block; cuts KMS request costs
# resource "aws_s3_bucket_server_side_encryption_configuration" "tfstate" {
#   bucket = aws_s3_bucket.tfstate.id

#   rule {
#     apply_server_side_encryption_by_default {
#       sse_algorithm = "AES256"
#     }
#   }
# }


resource "aws_dynamodb_table" "tfstate_lock" {
  name         = var.lock_table_name
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "LockID"

  attribute {
    name = "LockID"
    type = "S"
  }

  # Terraform refuses to destroy this table, so losing the lock by accident is
  # harder. Remove this block before running terraform destroy.
  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_lb" "example" {
  name                       = var.alb_name
  internal                   = false
  load_balancer_type         = "application"
  security_groups            = [aws_security_group.alb.id]
  subnets                    = data.aws_subnets.default.ids
  enable_deletion_protection = false
}

resource "aws_lb_listener" "example" {
  load_balancer_arn = aws_lb.example.arn
  port              = var.server_port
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
  port     = var.server_port
  protocol = "HTTP"
  vpc_id   = data.aws_vpc.default.id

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