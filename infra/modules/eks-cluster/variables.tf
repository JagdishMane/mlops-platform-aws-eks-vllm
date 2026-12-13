variable "cluster_name" {
  description = "EKS cluster name."
  type        = string
}

variable "kubernetes_version" {
  description = "Kubernetes minor version. Check what EKS supports with `aws eks describe-cluster-versions --default-only`."
  type        = string
  default     = "1.35"
}

variable "vpc_id" {
  description = "VPC to create the cluster in."
  type        = string
}

variable "subnet_ids" {
  description = "Private subnet ids for the control plane ENIs and all node groups."
  type        = list(string)
}

variable "endpoint_public_access_cidrs" {
  description = "CIDRs allowed to reach the public Kubernetes API endpoint. Set this to your own IP (x.x.x.x/32)."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "control_plane_log_types" {
  description = "Control plane log types sent to CloudWatch. Each one costs ingestion; `audit` is the useful one for the DR drill."
  type        = list(string)
  default     = ["audit"]
}

# ---------------------------------------------------------------------------
# CPU system pool
# ---------------------------------------------------------------------------
variable "system_instance_types" {
  description = "Instance types for the on-demand CPU system node group."
  type        = list(string)
  default     = ["t3.large"]
}

variable "system_node_count" {
  description = "min / max / desired size of the CPU system node group."
  type = object({
    min     = number
    max     = number
    desired = number
  })
  default = { min = 2, max = 4, desired = 2 }
}

# ---------------------------------------------------------------------------
# GPU pool
# ---------------------------------------------------------------------------
variable "gpu_instance_types" {
  description = <<-EOT
    GPU instance types for the spot node group. Listing several single-GPU types
    with 24 GB (A10G / L4) or 16 GB (T4) widens the spot pools EKS can draw from.
  EOT
  type        = list(string)
  default     = ["g5.xlarge", "g6.xlarge", "g4dn.xlarge"]
}

variable "gpu_capacity_type" {
  description = "SPOT (default, ~60-70% cheaper, can be reclaimed with 2 min notice) or ON_DEMAND."
  type        = string
  default     = "SPOT"

  validation {
    condition     = contains(["SPOT", "ON_DEMAND"], var.gpu_capacity_type)
    error_message = "gpu_capacity_type must be SPOT or ON_DEMAND."
  }
}

variable "gpu_node_count" {
  description = <<-EOT
    min / max / desired size of the GPU node group. desired defaults to 0 so
    `make up` never starts a GPU; use `make gpu-on` / `make gpu-off`.
    Terraform ignores later changes to desired (the module sets ignore_changes).
  EOT
  type = object({
    min     = number
    max     = number
    desired = number
  })
  default = { min = 0, max = 2, desired = 0 }
}

variable "gpu_disk_size_gb" {
  description = "Root volume size for GPU nodes. Container images for vLLM/CUDA plus model weights are large."
  type        = number
  default     = 150
}

variable "tags" {
  description = "Tags applied to every resource."
  type        = map(string)
  default     = {}
}
