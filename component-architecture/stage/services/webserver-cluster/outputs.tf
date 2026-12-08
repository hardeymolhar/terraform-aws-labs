# stage/services/webserver-cluster/outputs.tf

output "asg_name" {
  description = "Name of the Auto Scaling group"
  value       = aws_autoscaling_group.example.name
}

output "launch_template_id" {
  description = "ID of the launch template the ASG uses"
  value       = aws_launch_template.example.id
}

# Convenience: the URL to test the cluster, read from the alb component.
output "alb_url" {
  description = "URL of the load balancer in front of this cluster"
  value       = data.terraform_remote_state.alb.outputs.alb_url
}
