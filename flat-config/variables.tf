# Declarations only. Values are set per environment in envs/<env>.tfvars.

variable "aws_region" {
  description = "AWS region to deploy into."
  type        = string
}

variable "ssh_public_key_path" {
  description = "Public key registered as the EC2 key pair."
  type        = string
}

variable "ssh_allowed_cidrs" {
  description = "CIDRs allowed to SSH in. The ISP rotates egress IPs across these two /24s."
  type        = list(string)
}

variable "server_port" {
  description = "Port busybox httpd listens on, opened in the security group."
  type        = number
}

variable "feature_flags" {
  description = "Feature flags to enable/disable optional resources."
  type        = map(bool)
}

# -----------------------------------------------------------------------------
# Resource names
# -----------------------------------------------------------------------------
# AWS requires these names to be unique (per VPC, per region or, for S3,
# worldwide). Two environments deployed with the same names clash, so each
# environment sets its own values in envs/<env>.tfvars.

variable "key_pair_name_prefix" {
  description = "Prefix of the EC2 key pair name. The account ID is appended, and the private key is saved as ~/.ssh/aws/<name>.pem."
  type        = string
}

variable "alb_security_group_name" {
  description = "Security group attached to the load balancer. Unique per VPC."
  type        = string
}

variable "instance_security_group_name" {
  description = "Security group attached to the instances (SSH and httpd). Unique per VPC."
  type        = string
}

variable "instance_name" {
  description = "Name tag of the standalone EC2 instance."
  type        = string
}

variable "launch_template_name_prefix" {
  description = "Launch template name prefix. AWS adds a random suffix."
  type        = string
}

variable "asg_name_prefix" {
  description = "Auto Scaling group name prefix. AWS adds a random suffix."
  type        = string
}

variable "asg_instance_name" {
  description = "Name tag given to every instance the Auto Scaling group launches."
  type        = string
}

variable "state_bucket_name_prefix" {
  description = "Prefix of the Terraform state bucket. The account ID is appended because bucket names are unique worldwide."
  type        = string
}

variable "lock_table_name" {
  description = "DynamoDB table for state locking. Unique per region."
  type        = string
}

variable "alb_name" {
  description = "Application Load Balancer name. Unique per region; max 32 characters."
  type        = string

  validation {
    condition     = can(regex("^[A-Za-z0-9-]{1,32}$", var.alb_name)) && !startswith(var.alb_name, "-") && !endswith(var.alb_name, "-")
    error_message = "alb_name must be 1-32 letters, digits or hyphens, and can't start or end with a hyphen."
  }
}

variable "target_group_name" {
  description = "Target group name. Unique per region; max 32 characters."
  type        = string

  validation {
    condition     = can(regex("^[A-Za-z0-9-]{1,32}$", var.target_group_name)) && !startswith(var.target_group_name, "-") && !endswith(var.target_group_name, "-")
    error_message = "target_group_name must be 1-32 letters, digits or hyphens, and can't start or end with a hyphen."
  }
}
