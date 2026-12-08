# stage/services/webserver-cluster/var.tf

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

variable "min_size" {
  description = "Minimum number of instances in the Auto Scaling group"
  type        = number
  default     = 2
}

variable "max_size" {
  description = "Maximum number of instances in the Auto Scaling group"
  type        = number
  default     = 10
}

variable "launch_template_name_prefix" {
  description = "Launch template name prefix. AWS adds a random suffix."
  type        = string
  default     = "busybox-web-stage"
}

variable "asg_name_prefix" {
  description = "Auto Scaling group name prefix. AWS adds a random suffix."
  type        = string
  default     = "busybox-web-asg-stage"
}

variable "asg_instance_name" {
  description = "Name tag given to every instance the Auto Scaling group launches"
  type        = string
  default     = "terraform-asg-example-stage"
}

variable "cluster_name" {
  description = "Name of the webserver cluster"
  type        = string
  default     = "busybox-web-cluster-stage"
}

variable "server_port" {
  description = "Port number the webserver listens on"
  type        = number
  default     = 8080
}