output "vpc_id" {
  description = "VPC id."
  value       = module.vpc.vpc_id
}

output "vpc_cidr" {
  description = "VPC CIDR block."
  value       = module.vpc.vpc_cidr_block
}

output "azs" {
  description = "Availability zones in use."
  value       = local.azs
}

output "private_subnet_ids" {
  description = "Private subnet ids (nodes, internal load balancers)."
  value       = module.vpc.private_subnets
}

output "public_subnet_ids" {
  description = "Public subnet ids (internet-facing load balancers, NAT)."
  value       = module.vpc.public_subnets
}

output "nat_public_ips" {
  description = "Elastic IPs of the NAT gateway(s)."
  value       = module.vpc.nat_public_ips
}
