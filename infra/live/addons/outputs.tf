output "gpu_operator_namespace" {
  description = "Namespace of the NVIDIA GPU Operator and DCGM exporter."
  value       = module.gpu_operator.namespace
}

output "gateway" {
  description = "Shared Gateway (namespace/name) for HTTPRoutes."
  value       = module.ingress.gateway_name
}

output "default_storage_class" {
  description = "Default StorageClass for PVCs."
  value       = kubernetes_storage_class_v1.gp3.metadata[0].name
}
