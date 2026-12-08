# stage/services/webserver-single/var.tf

variable "aws_region" {
  description = "AWS region to deploy into"
  type        = string
  default     = "eu-north-1"
}

variable "instance_type" {
  description = "EC2 instance type. t2.micro does not exist in eu-north-1; t3.micro is the free-tier size there."
  type        = string
  default     = "t3.micro"
}

variable "instance_name" {
  description = "Name tag of the standalone EC2 instance"
  type        = string
  default     = "busybox-web-single-stage"
}
