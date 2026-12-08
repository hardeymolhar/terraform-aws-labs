# stage/ssh-key/outputs.tf

output "key_name" {
  description = "Name of the EC2 key pair. Consumers pass this as key_name."
  value       = terraform_data.key_pair.output.name
}

output "key_path" {
  description = "Local path of the private key, for ssh -i"
  value       = terraform_data.key_pair.output.path
}
