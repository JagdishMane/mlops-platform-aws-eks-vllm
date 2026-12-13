data "terraform_remote_state" "network" {
  backend = "s3"

  config = {
    bucket = var.state_bucket
    key    = "layers/network/terraform.tfstate"
    region = var.region
  }
}

data "terraform_remote_state" "eks" {
  backend = "s3"

  config = {
    bucket = var.state_bucket
    key    = "layers/eks/terraform.tfstate"
    region = var.region
  }
}

# ---------------------------------------------------------------------------
# Layer 3: cluster add-ons (Helm). Destroyed first by `make down`, so any load
# balancers created from inside Kubernetes are cleaned up before the VPC goes.
# ---------------------------------------------------------------------------

# Default StorageClass: encrypted gp3 via the EBS CSI driver. Used by
# PostgreSQL/pgvector, MinIO and MLflow in Phase 2. WaitForFirstConsumer keeps
# each volume in the same AZ as the pod that mounts it.
resource "kubernetes_storage_class_v1" "gp3" {
  metadata {
    name = "gp3"
    annotations = {
      "storageclass.kubernetes.io/is-default-class" = "true"
    }
  }

  storage_provisioner    = "ebs.csi.aws.com"
  reclaim_policy         = "Delete"
  volume_binding_mode    = "WaitForFirstConsumer"
  allow_volume_expansion = true

  parameters = {
    type      = "gp3"
    encrypted = "true"
  }
}

resource "helm_release" "metrics_server" {
  name       = "metrics-server"
  repository = "https://kubernetes-sigs.github.io/metrics-server/"
  chart      = "metrics-server"
  version    = var.metrics_server_chart_version
  namespace  = "kube-system"

  values = [yamlencode({
    nodeSelector = local.system_node_selector
  })]
}

module "gpu_operator" {
  source = "../../modules/gpu-operator"

  chart_version = var.gpu_operator_chart_version
  values        = [file("${local.repo_root}/platform/gpu-operator/values.yaml")]

  # Flip to true in Phase 5 once kube-prometheus-stack installs the CRDs.
  enable_service_monitor = false
}

module "ingress" {
  source = "../../modules/ingress"

  cluster_name         = local.eks.cluster_name
  region               = var.region
  vpc_id               = local.network.vpc_id
  system_node_selector = local.system_node_selector

  create_public_gateway = var.create_public_gateway
  gateway_chart_path    = "${local.repo_root}/platform/charts/platform-gateway"

  tags = local.tags
}
