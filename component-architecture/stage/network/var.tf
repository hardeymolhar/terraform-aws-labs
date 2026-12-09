# stage/network/var.tf

variable "aws_region" {
  description = "AWS region to deploy into"
  type        = string
  default     = "eu-north-1"
}

variable "server_port" {
  description = "Port busybox httpd listens on. Exported as an output so the ALB and the compute components use the same value."
  type        = number
  default     = 8080
}

variable "ssh_allowed_cidrs" {
  description = "Extra fixed CIDRs allowed to SSH in and to reach httpd directly. The public IP of the machine running Terraform is added automatically."
  type        = list(string)
  default     = []
}

variable "ssh_extra_cidrs" {
  description = "Extra CIDRs allowed SSH (port 22) only, on the instance security group. Not added to httpd or the ALB."
  type        = list(string)
  default     = []
}

variable "alb_security_group_name" {
  description = "Security group attached to the load balancer. Unique per VPC."
  type        = string
  default     = "busybox-alb-stage"
}

variable "instance_security_group_name" {
  description = "Security group attached to the instances (SSH and httpd). Unique per VPC."
  type        = string
  default     = "allow-ssh-stage"
}
