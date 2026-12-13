data "terraform_remote_state" "network" {
  backend = "s3"

  config = {
    bucket = var.state_bucket
    key    = "layers/network/terraform.tfstate"
    region = var.region
  }
}

# Layer 2: EKS control plane + CPU system pool + tainted spot GPU pool.
module "eks_cluster" {
  source = "../../modules/eks-cluster"

  cluster_name       = local.cluster_name
  kubernetes_version = var.kubernetes_version

  vpc_id                       = data.terraform_remote_state.network.outputs.vpc_id
  subnet_ids                   = data.terraform_remote_state.network.outputs.private_subnet_ids
  endpoint_public_access_cidrs = var.api_allowed_cidrs

  system_instance_types = ["t3.large"]
  system_node_count     = { min = 2, max = 3, desired = 2 }

  gpu_instance_types = var.gpu_instance_types
  gpu_capacity_type  = var.gpu_capacity_type
  gpu_node_count     = { min = 0, max = var.gpu_max_nodes, desired = 0 }

  tags = local.tags
}
