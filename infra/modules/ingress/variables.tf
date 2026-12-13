variable "cluster_name" {
  description = "EKS cluster name."
  type        = string
}

variable "region" {
  description = "AWS region of the cluster."
  type        = string
}

variable "vpc_id" {
  description = "VPC id (lets the load balancer controller skip IMDS lookups)."
  type        = string
}

variable "system_node_selector" {
  description = "nodeSelector that pins controllers and the Envoy data plane to the CPU system pool."
  type        = map(string)
}

variable "lb_controller_chart_version" {
  description = "aws-load-balancer-controller chart version (https://github.com/aws/eks-charts)."
  type        = string
  default     = "3.7.1"
}

variable "envoy_gateway_chart_version" {
  description = "Envoy Gateway chart version (https://github.com/envoyproxy/gateway/releases)."
  type        = string
  default     = "v1.10.1"
}

variable "create_public_gateway" {
  description = "Create the shared internet-facing Gateway (provisions one NLB, ≈ $0.0225/hour)."
  type        = bool
  default     = true
}

variable "gateway_chart_path" {
  description = "Path to the local Helm chart that defines the GatewayClass, EnvoyProxy and Gateway."
  type        = string
}

variable "tags" {
  description = "Tags for AWS resources."
  type        = map(string)
  default     = {}
}
