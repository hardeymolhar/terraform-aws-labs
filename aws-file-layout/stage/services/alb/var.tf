# stage/services/alb/var.tf

variable "aws_region" {
  description = "AWS region to deploy into"
  type        = string
  default     = "eu-north-1"
}

variable "alb_name" {
  description = "Application Load Balancer name. Unique per region; max 32 characters."
  type        = string
  default     = "busybox-web-lb-stage"

  validation {
    condition     = can(regex("^[A-Za-z0-9-]{1,32}$", var.alb_name)) && !startswith(var.alb_name, "-") && !endswith(var.alb_name, "-")
    error_message = "alb_name must be 1-32 letters, digits or hyphens, and can't start or end with a hyphen."
  }
}

variable "target_group_name" {
  description = "Target group name. Unique per region; max 32 characters."
  type        = string
  default     = "busybox-web-tg-stage"

  validation {
    condition     = can(regex("^[A-Za-z0-9-]{1,32}$", var.target_group_name)) && !startswith(var.target_group_name, "-") && !endswith(var.target_group_name, "-")
    error_message = "target_group_name must be 1-32 letters, digits or hyphens, and can't start or end with a hyphen."
  }
}
