output "gateway_name" {
  description = "Name/namespace of the shared Gateway that HTTPRoutes attach to."
  value       = var.create_public_gateway ? "platform-ingress/platform-gateway" : null
}

output "lb_controller_role_arn" {
  description = "IAM role used by the AWS Load Balancer Controller."
  value       = aws_iam_role.lb_controller.arn
}
