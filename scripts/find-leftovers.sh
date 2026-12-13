#!/usr/bin/env bash
# Lists resources that commonly survive `terraform destroy` and keep billing.
#   usage: find-leftovers.sh <region> <cluster>
set -uo pipefail
region=$1
cluster=$2
found=0

section() { printf '\n== %s\n' "$1"; }
show() {
  if [[ -n "$1" && "$1" != "None" ]]; then
    echo "$1"
    found=1
  else
    echo "(none)"
  fi
}

section "Load balancers tagged for $cluster (created by the AWS Load Balancer Controller)"
show "$(aws resourcegroupstaggingapi get-resources --region "$region" \
  --resource-type-filters elasticloadbalancing:loadbalancer \
  --tag-filters "Key=elbv2.k8s.aws/cluster,Values=$cluster" \
  --query 'ResourceTagMappingList[].ResourceARN' --output text)"

section "Unattached EBS volumes (PVCs whose cluster is gone)"
show "$(aws ec2 describe-volumes --region "$region" --filters Name=status,Values=available \
  --query 'Volumes[].[VolumeId,Size,CreateTime]' --output text)"

section "Unassociated Elastic IPs"
show "$(aws ec2 describe-addresses --region "$region" \
  --query 'Addresses[?AssociationId==`null`].[AllocationId,PublicIp]' --output text)"

section "NAT gateways still available"
show "$(aws ec2 describe-nat-gateways --region "$region" --filter Name=state,Values=available \
  --query 'NatGateways[].[NatGatewayId,VpcId]' --output text)"

section "EBS snapshots you own (Velero or manual; keep the ones you mean to keep)"
echo "$(aws ec2 describe-snapshots --region "$region" --owner-ids self \
  --query 'length(Snapshots)' --output text) snapshot(s)"

if (( found )); then
  echo
  echo "Some billable resources remain. Delete them if they belong to this lab."
  exit 2
fi
echo
echo "No leftovers found."
