resource "helm_release" "gpu_operator" {
  name             = "gpu-operator"
  repository       = "https://helm.ngc.nvidia.com/nvidia"
  chart            = "gpu-operator"
  version          = var.chart_version
  namespace        = var.namespace
  create_namespace = true

  # Helm waits for the operator Deployment only. The operands (device plugin,
  # DCGM exporter, validator) are DaemonSets the operator creates, and they
  # stay at 0 pods until a GPU node joins, so `make up` with 0 GPUs is fine.
  wait    = true
  timeout = 600

  values = var.values

  set = [
    {
      name  = "dcgmExporter.serviceMonitor.enabled"
      value = tostring(var.enable_service_monitor)
    },
  ]
}
