output "cluster_name" {
  description = "EKS cluster name."
  value       = module.eks.cluster_name
}

output "cluster_endpoint" {
  description = "Kubernetes API endpoint."
  value       = module.eks.cluster_endpoint
}

output "cluster_certificate_authority_data" {
  description = "Base64 cluster CA certificate."
  value       = module.eks.cluster_certificate_authority_data
}

output "cluster_version" {
  description = "Kubernetes version of the control plane."
  value       = module.eks.cluster_version
}

output "oidc_provider_arn" {
  description = "IRSA OIDC provider ARN (for tools that do not support Pod Identity yet)."
  value       = module.eks.oidc_provider_arn
}

output "node_security_group_id" {
  description = "Security group shared by all managed nodes."
  value       = module.eks.node_security_group_id
}

output "gpu_node_group_name" {
  description = "Physical name of the GPU node group (used by `make gpu-on` / `gpu-off`)."
  value       = split(":", module.eks.eks_managed_node_groups["gpu"].node_group_id)[1]
}

output "system_node_group_name" {
  description = "Physical name of the CPU system node group."
  value       = split(":", module.eks.eks_managed_node_groups["system"].node_group_id)[1]
}

output "gpu_taint_key" {
  description = "Taint key on GPU nodes; workloads must tolerate it."
  value       = local.gpu_taint_key
}

output "node_role_label" {
  description = "Label key that distinguishes system and gpu nodes."
  value       = local.node_role_label
}
