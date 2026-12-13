# Layer 1: VPC. Cheap to keep (only the NAT gateway costs money, ≈ $0.045/h),
# but `make down` destroys it too unless you run `make down-keep-network`.
module "network" {
  source = "../../modules/network"

  name         = local.name
  cluster_name = local.cluster_name
  az_count     = 3

  single_nat_gateway = true

  tags = local.tags
}
