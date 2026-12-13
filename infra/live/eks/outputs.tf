output "cluster_name" {
  description = "EKS cluster name."
  value       = module.eks_cluster.cluster_name
}

output "cluster_endpoint" {
  description = "Kubernetes API endpoint."
  value       = module.eks_cluster.cluster_endpoint
}

output "cluster_certificate_authority_data" {
  description = "Cluster CA (base64)."
  value       = module.eks_cluster.cluster_certificate_authority_data
}

output "oidc_provider_arn" {
  description = "OIDC provider ARN for IRSA."
  value       = module.eks_cluster.oidc_provider_arn
}

output "gpu_node_group_name" {
  description = "GPU node group name (for make gpu-on / gpu-off)."
  value       = module.eks_cluster.gpu_node_group_name
}

output "system_node_group_name" {
  description = "System node group name."
  value       = module.eks_cluster.system_node_group_name
}

output "node_role_label" {
  description = "Label key separating system and gpu nodes."
  value       = module.eks_cluster.node_role_label
}

output "gpu_taint_key" {
  description = "Taint key on GPU nodes."
  value       = module.eks_cluster.gpu_taint_key
}

output "kubeconfig_command" {
  description = "Command to point kubectl at the cluster."
  value       = "aws eks update-kubeconfig --region ${var.region} --name ${module.eks_cluster.cluster_name}"
}
