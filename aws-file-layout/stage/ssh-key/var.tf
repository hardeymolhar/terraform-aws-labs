# stage/ssh-key/var.tf

variable "aws_region" {
  description = "Region the key pair is created in (key pairs are regional)"
  type        = string
  default     = "eu-north-1"
}

variable "key_pair_name_prefix" {
  description = "Prefix of the EC2 key pair name. The account ID is appended, and the private key is saved as ~/.ssh/aws/<name>.pem."
  type        = string
  default     = "aws-stage-key"
}
