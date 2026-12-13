locals {
  name         = "${var.project}-${var.environment}"
  cluster_name = local.name

  tags = {
    Project     = var.project
    Environment = var.environment
    ManagedBy   = "terraform"
    Layer       = "network"
    Repo        = "mlops-platform-aws-eks-vllm"
  }
}
