# ===========================================================================
# 1. AWS Load Balancer Controller
#    Turns Kubernetes Services of type LoadBalancer into NLBs and Ingresses
#    into ALBs. The Envoy Gateway data plane below is exposed through it.
# ===========================================================================
data "aws_iam_policy_document" "pod_identity_trust" {
  statement {
    actions = ["sts:AssumeRole", "sts:TagSession"]

    principals {
      type        = "Service"
      identifiers = ["pods.eks.amazonaws.com"]
    }
  }
}

resource "aws_iam_policy" "lb_controller" {
  name_prefix = "${substr(var.cluster_name, 0, 20)}-aws-lbc-"
  description = "AWS Load Balancer Controller (upstream policy, see aws-lb-controller-iam-policy.json)"
  policy      = file("${path.module}/aws-lb-controller-iam-policy.json")
  tags        = var.tags
}

resource "aws_iam_role" "lb_controller" {
  name_prefix        = "${substr(var.cluster_name, 0, 20)}-aws-lbc-"
  assume_role_policy = data.aws_iam_policy_document.pod_identity_trust.json
  tags               = var.tags
}

resource "aws_iam_role_policy_attachment" "lb_controller" {
  role       = aws_iam_role.lb_controller.name
  policy_arn = aws_iam_policy.lb_controller.arn
}

locals {
  lbc_namespace       = "kube-system"
  lbc_service_account = "aws-load-balancer-controller"
}

resource "aws_eks_pod_identity_association" "lb_controller" {
  cluster_name    = var.cluster_name
  namespace       = local.lbc_namespace
  service_account = local.lbc_service_account
  role_arn        = aws_iam_role.lb_controller.arn
  tags            = var.tags
}

resource "helm_release" "lb_controller" {
  name       = "aws-load-balancer-controller"
  repository = "https://aws.github.io/eks-charts"
  chart      = "aws-load-balancer-controller"
  version    = var.lb_controller_chart_version
  namespace  = local.lbc_namespace

  values = [yamlencode({
    clusterName  = var.cluster_name
    region       = var.region
    vpcId        = var.vpc_id
    replicaCount = 1
    nodeSelector = var.system_node_selector
    serviceAccount = {
      create = true
      name   = local.lbc_service_account
    }
  })]

  depends_on = [
    aws_eks_pod_identity_association.lb_controller,
    aws_iam_role_policy_attachment.lb_controller,
  ]
}

# ===========================================================================
# 2. Envoy Gateway (Gateway API implementation)
#    Gateway API is what KServe (Phase 4) uses for routing and is the
#    forward-looking replacement for Ingress. Envoy Gateway also has an AI
#    Gateway extension for LLM traffic if you want to explore it later.
# ===========================================================================
resource "helm_release" "envoy_gateway" {
  name             = "envoy-gateway"
  repository       = "oci://docker.io/envoyproxy"
  chart            = "gateway-helm"
  version          = var.envoy_gateway_chart_version
  namespace        = "envoy-gateway-system"
  create_namespace = true

  values = [yamlencode({
    deployment = {
      replicas = 1
      pod = {
        nodeSelector = var.system_node_selector
      }
    }
  })]

  # The controller must still be running when the Gateway's Service is
  # deleted, or the NLB is orphaned. Terraform destroys in reverse order.
  depends_on = [helm_release.lb_controller]
}

# GatewayClass + EnvoyProxy (NLB settings) + shared Gateway, packaged as a tiny
# local chart so Terraform does not need the CRDs to exist at plan time.
resource "helm_release" "platform_gateway" {
  count = var.create_public_gateway ? 1 : 0

  name             = "platform-gateway"
  chart            = var.gateway_chart_path
  namespace        = "platform-ingress"
  create_namespace = true

  values = [yamlencode({
    nodeSelector = var.system_node_selector
  })]

  depends_on = [helm_release.envoy_gateway]
}
