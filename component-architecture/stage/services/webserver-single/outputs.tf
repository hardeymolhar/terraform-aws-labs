# stage/services/webserver-single/outputs.tf

output "public_ip" {
  description = "Public IP of the standalone instance"
  value       = aws_instance.example.public_ip
}

output "web_url" {
  description = "Direct URL of the instance's httpd"
  value       = "http://${aws_instance.example.public_ip}:${local.server_port}"
}

output "ssh_command" {
  description = "SSH command. Amazon Linux 2023 user is ec2-user."
  value       = "ssh -i ${data.terraform_remote_state.ssh_key.outputs.key_path} ec2-user@${aws_instance.example.public_ip}"
}
