output "public_ips" {
  type  = list(string)
  value = [local.public_ips]
}

output "instance_names" {
  type  = list(string)
  value = [aws_instance.example.tags["Name"]]
}

output "web_urls" {
  type  = list(string)
  value = ["http://${local.public_ips}:${var.server_port}"]
}

output "ssh_commands" {
  # Amazon Linux 2023 user. Ubuntu AMIs use "ubuntu" instead.
  type  = list(string)
  value = ["ssh -i ${local.key_path} ec2-user@${local.public_ips}"]
}

output "alb_dns_name" {
  value = aws_lb.example.dns_name
}

output "aws_bucket_name" {
  value = aws_s3_bucket.tfstate.bucket
}

# Command that deletes the dev state file from the state bucket (step 3 of
# moving the existing resources into the lab state). Terraform only prints it;
# copy and run it yourself. Bucket versioning keeps the old copy recoverable.
# An output can't read another output, so the bucket comes from the same
# resource as aws_bucket_name. The key must match `key` in backends/dev.hcl.
output "dev_state_rm_command" {
  value = "aws s3 rm s3://${aws_s3_bucket.tfstate.bucket}/busybox-web/dev/dev.tfstate"
}

# output "public_ips" {
#   type  = list(string)
#   value = [for instance in aws_instance.example : instance.public_ip]
# }

# output "web_url" {
#   type  = list(string)
#   value = [for web_url in aws_instance.example : "http://${instance.public_ip}:8080"]
# }

# output "ssh_command" {
#   # Amazon Linux 2023 user. Ubuntu AMIs use "ubuntu" instead.
#   type  = list(string)
#   value = [for ssh_command in aws_instance.example : "ssh -i ~/.ssh/aws-lab-key ec2-user@${instance.public_ip}"]
# }
