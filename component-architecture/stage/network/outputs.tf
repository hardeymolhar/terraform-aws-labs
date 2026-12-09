# stage/network/outputs.tf
#
# The contract other components read with terraform_remote_state. Renaming or
# removing an output here breaks every consumer on its next plan.

output "vpc_id" {
  description = "ID of the default VPC"
  value       = data.aws_vpc.default.id
}

output "subnet_ids" {
  description = "IDs of the default VPC's subnets (one per AZ)"
  value       = data.aws_subnets.default.ids
}

output "availability_zones" {
  description = "Names of the available AZs in the region"
  value       = data.aws_availability_zones.available.names
}

output "alb_security_group_id" {
  description = "Security group for the load balancer"
  value       = aws_security_group.alb.id
}

output "instance_security_group_id" {
  description = "Security group for the EC2 instances (SSH + httpd)"
  value       = aws_security_group.ssh.id
}

output "server_port" {
  description = "Port httpd listens on. Single source of truth for ALB, cluster and single instance."
  value       = var.server_port
}

output "client_cidr" {
  description = "Public IP of the machine that ran the last apply, as allowed in the security groups"
  value       = local.client_cidr
}
