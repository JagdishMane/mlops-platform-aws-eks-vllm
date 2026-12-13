locals {
  name         = "${var.project}-${var.environment}"
  cluster_name = local.name

  tags = {
    Project     = var.project
    Environment = var.environment
    ManagedBy   = "terraform"
    Layer       = "addons"
    Repo        = "mlops-platform-aws-eks-vllm"
  }
}

locals {
  eks     = data.terraform_remote_state.eks.outputs
  network = data.terraform_remote_state.network.outputs

  # Everything that is not a GPU workload is pinned to the system pool.
  system_node_selector = { (local.eks.node_role_label) = "system" }

  repo_root = "${path.root}/../../.."
}
