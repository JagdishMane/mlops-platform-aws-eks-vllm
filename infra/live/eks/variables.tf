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

variable "kubernetes_version" {
  description = "EKS Kubernetes version."
  type        = string
  default     = "1.35"
}

variable "api_allowed_cidrs" {
  description = "CIDRs allowed to reach the public Kubernetes API. Set to your IP/32."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "gpu_instance_types" {
  description = "Instance types for the spot GPU node group."
  type        = list(string)
  default     = ["g5.xlarge", "g6.xlarge", "g4dn.xlarge"]
}

variable "gpu_capacity_type" {
  description = "SPOT or ON_DEMAND for the GPU node group."
  type        = string
  default     = "SPOT"
}

variable "gpu_max_nodes" {
  description = "Upper bound for the GPU node group (your spot G-instance vCPU quota must allow max * 4 vCPUs)."
  type        = number
  default     = 2
}
