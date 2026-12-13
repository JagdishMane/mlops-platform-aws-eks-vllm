locals {
  # Scheduling contract. These keys are documented in docs/scheduling-policy.md
  # and used by the GPU Operator values, example workloads and later phases.
  gpu_taint_key = "nvidia.com/gpu"

  node_role_label = "platform.mlops/node-role"
}

module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 21.30"

  name               = var.cluster_name
  kubernetes_version = var.kubernetes_version

  vpc_id     = var.vpc_id
  subnet_ids = var.subnet_ids

  # Public endpoint so you can reach it from your laptop; restrict the CIDRs.
  endpoint_public_access       = true
  endpoint_private_access      = true
  endpoint_public_access_cidrs = var.endpoint_public_access_cidrs

  # The identity running terraform becomes cluster admin via an access entry.
  authentication_mode                      = "API"
  enable_cluster_creator_admin_permissions = true

  # EKS already envelope-encrypts all Kubernetes API data with an AWS-owned key.
  # A customer-managed KMS key adds $1/month and a 7-30 day pending-deletion
  # key on every `make down`, so it is off for this ephemeral lab.
  create_kms_key    = false
  encryption_config = null

  enabled_log_types                      = var.control_plane_log_types
  cloudwatch_log_group_retention_in_days = 7

  # Lab cluster: must be destroyable by `make down`.
  deletion_protection = false

  addons = {
    # Networking and pod identity must exist before nodes join.
    vpc-cni = {
      before_compute = true
    }
    eks-pod-identity-agent = {
      before_compute = true
    }
    kube-proxy = {}
    coredns = {
      configuration_values = jsonencode({
        nodeSelector = { (local.node_role_label) = "system" }
      })
    }
    # Block storage for PostgreSQL/pgvector, MinIO and MLflow in Phase 2,
    # and the volume snapshots Velero takes in Phase 2 / 6.
    aws-ebs-csi-driver = {
      pod_identity_association = [{
        role_arn        = aws_iam_role.ebs_csi.arn
        service_account = "ebs-csi-controller-sa"
      }]
    }
  }

  eks_managed_node_groups = {
    # -----------------------------------------------------------------------
    # CPU system pool: on-demand, untainted. Runs cluster add-ons, the GPU
    # Operator control plane, ingress, and (later) MLflow, Postgres, MinIO,
    # Prometheus. Anything that does not ask for a GPU lands here.
    # -----------------------------------------------------------------------
    system = {
      ami_type       = "AL2023_x86_64_STANDARD"
      instance_types = var.system_instance_types
      capacity_type  = "ON_DEMAND"

      min_size     = var.system_node_count.min
      max_size     = var.system_node_count.max
      desired_size = var.system_node_count.desired

      labels = {
        (local.node_role_label) = "system"
      }

      iam_role_additional_policies = {
        ssm = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
      }
    }

    # -----------------------------------------------------------------------
    # GPU pool: spot, tainted, scale-to-zero. Only pods that tolerate
    # nvidia.com/gpu:NoSchedule (and should also request nvidia.com/gpu)
    # can land here. The EKS NVIDIA AL2023 AMI ships the driver and the
    # container toolkit, so the GPU Operator skips installing them.
    # -----------------------------------------------------------------------
    gpu = {
      ami_type       = "AL2023_x86_64_NVIDIA"
      instance_types = var.gpu_instance_types
      capacity_type  = var.gpu_capacity_type

      min_size     = var.gpu_node_count.min
      max_size     = var.gpu_node_count.max
      desired_size = var.gpu_node_count.desired

      labels = {
        (local.node_role_label)      = "gpu"
        "platform.mlops/capacity"    = lower(var.gpu_capacity_type)
        "platform.mlops/accelerator" = "nvidia"
      }

      taints = {
        gpu = {
          key    = local.gpu_taint_key
          value  = "true"
          effect = "NO_SCHEDULE"
        }
      }

      block_device_mappings = {
        root = {
          device_name = "/dev/xvda"
          ebs = {
            volume_size           = var.gpu_disk_size_gb
            volume_type           = "gp3"
            encrypted             = true
            delete_on_termination = true
          }
        }
      }

      # Replace one node at a time; spot interruptions are handled by EKS
      # capacity rebalancing on managed node groups.
      update_config = {
        max_unavailable = 1
      }

      iam_role_additional_policies = {
        ssm = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
      }
    }
  }

  tags = var.tags
}

# ---------------------------------------------------------------------------
# EBS CSI driver IAM role (EKS Pod Identity).
# ---------------------------------------------------------------------------
data "aws_iam_policy_document" "pod_identity_trust" {
  statement {
    actions = ["sts:AssumeRole", "sts:TagSession"]

    principals {
      type        = "Service"
      identifiers = ["pods.eks.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "ebs_csi" {
  name_prefix        = "${substr(var.cluster_name, 0, 20)}-ebs-csi-"
  assume_role_policy = data.aws_iam_policy_document.pod_identity_trust.json
  tags               = var.tags
}

resource "aws_iam_role_policy_attachment" "ebs_csi" {
  role       = aws_iam_role.ebs_csi.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonEBSCSIDriverPolicy"
}
