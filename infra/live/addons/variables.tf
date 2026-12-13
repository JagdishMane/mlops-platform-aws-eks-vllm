variable "region" {
  description = "AWS region."
  type        = string
  default     = "us-east-1"
}

variable "project" {
  description = "Short project name used in resource names."
  type        = string
  default     = "mlops"
}

variable "environment" {
  description = "Environment name (dev, stage...)."
  type        = string
  default     = "dev"
}

variable "state_bucket" {
  description = "S3 bucket holding Terraform state (output of infra/bootstrap). The Makefile sets TF_VAR_state_bucket."
  type        = string
}

variable "create_public_gateway" {
  description = "Create the shared internet-facing Gateway (one NLB). Set false to save ≈ $16/month while you only use port-forward."
  type        = bool
  default     = true
}

variable "gpu_operator_chart_version" {
  description = "NVIDIA GPU Operator chart version."
  type        = string
  default     = "v26.7.3"
}

variable "metrics_server_chart_version" {
  description = "metrics-server chart version (needed for HPA and `kubectl top`)."
  type        = string
  default     = "3.13.1"
}
