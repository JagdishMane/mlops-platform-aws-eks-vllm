variable "chart_version" {
  description = "NVIDIA GPU Operator Helm chart version (https://github.com/NVIDIA/gpu-operator/releases)."
  type        = string
  default     = "v26.7.3"
}

variable "namespace" {
  description = "Namespace for the GPU Operator and its operands (device plugin, DCGM exporter, GFD, NFD)."
  type        = string
  default     = "gpu-operator"
}

variable "values" {
  description = "Helm values documents, applied in order (later wins). Typically the contents of platform/gpu-operator/values.yaml."
  type        = list(string)
  default     = []
}

variable "enable_service_monitor" {
  description = "Create a ServiceMonitor for DCGM Exporter. Needs the Prometheus Operator CRDs, which arrive with kube-prometheus-stack in Phase 5."
  type        = bool
  default     = false
}
