#!/usr/bin/env bash
# Scale the GPU managed node group. Terraform ignores desired_size changes,
# so this does not cause drift.
#   usage: gpu-scale.sh <cluster> <region> <count>
set -euo pipefail
cluster=$1
region=$2
count=$3

ng=$(aws eks list-nodegroups --cluster-name "$cluster" --region "$region" \
  --query "nodegroups[?starts_with(@, 'gpu')]|[0]" --output text)
if [[ -z "$ng" || "$ng" == "None" ]]; then
  echo "No gpu node group found in $cluster"
  exit 1
fi

max=$(aws eks describe-nodegroup --cluster-name "$cluster" --nodegroup-name "$ng" --region "$region" \
  --query 'nodegroup.scalingConfig.maxSize' --output text)
if (( count > max )); then
  echo "Requested $count GPU nodes but maxSize is $max"
  exit 1
fi

echo "Scaling $ng to $count node(s)..."
aws eks update-nodegroup-config --cluster-name "$cluster" --nodegroup-name "$ng" --region "$region" \
  --scaling-config "minSize=0,maxSize=$max,desiredSize=$count" --query 'update.id' --output text

if (( count > 0 )); then
  echo "Waiting for GPU node(s) to register (spot capacity can take a few minutes)..."
  for _ in $(seq 1 60); do
    ready=$(kubectl get nodes -l platform.mlops/node-role=gpu --no-headers 2>/dev/null | grep -c ' Ready' || true)
    if (( ready >= count )); then break; fi
    sleep 10
  done
  kubectl get nodes -l platform.mlops/node-role=gpu -o wide || true
  echo "The GPU Operator validates the node next; nvidia.com/gpu appears in allocatable after 2-4 min:"
  echo "  kubectl get nodes -o custom-columns='NODE:.metadata.name,GPUS:.status.allocatable.nvidia\.com/gpu'"
fi
