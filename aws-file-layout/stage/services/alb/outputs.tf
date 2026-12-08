# stage/services/alb/outputs.tf

output "alb_dns_name" {
  description = "Public DNS name of the load balancer"
  value       = aws_lb.example.dns_name
}

output "alb_url" {
  description = "URL clients use (the listener is on server_port, not 80)"
  value       = "http://${aws_lb.example.dns_name}:${local.server_port}"
}

output "target_group_arn" {
  description = "Target group the Auto Scaling group registers its instances into"
  value       = aws_lb_target_group.example.arn
}

output "listener_arn" {
  description = "HTTP listener ARN, for additional listener rules"
  value       = aws_lb_listener.example.arn
}
