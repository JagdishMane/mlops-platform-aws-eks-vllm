# Runbook: bring the Phase 1 platform up and down

## Prerequisites

- An AWS account with admin access for the lab, and the AWS CLI v2 signed in
  (`aws sts get-caller-identity` works). Prefer IAM Identity Center or a
  named profile over long-lived keys.
- Terraform ≥ 1.10, kubectl, helm 3, make, bash. On Windows use WSL2 (Ubuntu 24.04);
  see [Prerequisites](../../README.md#prerequisites). Check with `make check-tools`.
- Spot G and VT vCPU quota ≥ 8 in the region (see `docs/cost.md`).

## Once

```bash
make bootstrap BUDGET_EMAIL=you@example.com   # writes infra/backend.hcl
echo 'api_allowed_cidrs = ["'"$(curl -s https://checkip.amazonaws.com)"'/32"]' > infra/live/eks/terraform.tfvars
```

## Each cloud session

```bash
make up                 # about 15-20 min: network (~3), eks (~12), addons (~4)
make status             # system nodes Ready, gpu-operator pods running
make gpu-on             # one spot GPU node, about 3-6 min to allocatable GPU
kubectl apply -f platform/examples/gpu-smoke-test.yaml
kubectl logs -f job/gpu-smoke-test
make gpu-off
make down               # reverse order, then the leftover check
```

Record how long `make up`, `gpu-on` and `make down` take each time. Those
numbers feed the Phase 4 autoscaling cooldowns and the Phase 6 RTO.

## Checks after `make up`

| Check | Command | Expected |
|---|---|---|
| Nodes | `kubectl get nodes -L platform.mlops/node-role` | 2 `system`, 0 `gpu` |
| Add-ons | `kubectl get pods -A` | all Running |
| GPU Operator | `kubectl get pods -n gpu-operator` | operator + NFD running |
| Gateway | `kubectl get gateway -A` | `PROGRAMMED=True`, NLB hostname |
| Storage | `kubectl get storageclass` | `gp3 (default)` |

After `make gpu-on` also check:

```bash
kubectl get nodes -o custom-columns='NODE:.metadata.name,GPUS:.status.allocatable.nvidia\.com/gpu'
kubectl -n gpu-operator port-forward ds/nvidia-dcgm-exporter 9400 &
curl -s localhost:9400/metrics | grep DCGM_FI_DEV_GPU_UTIL
```

## Troubleshooting

- **GPU node never appears.** Check the node group's health in the EKS
  console. `UnfulfillableCapacity` or `InsufficientInstanceCapacity` means
  there's no spot capacity right now: add instance types, try another region,
  or set `gpu_capacity_type = "ON_DEMAND"` for the session. A
  `VcpuLimitExceeded` error means the spot quota is still 0.
- **`nvidia.com/gpu` stays at 0.** `kubectl logs -n gpu-operator
  -l app=nvidia-operator-validator`. On the EKS NVIDIA AMI, `driver.enabled`
  and `toolkit.enabled` must be false (they are, in
  `platform/gpu-operator/values.yaml`).
- **`make down` hangs on the network layer.** Something still holds an ENI
  in the VPC, usually a load balancer created outside Terraform. Run
  `make leftovers`, delete it, and run `make destroy LAYER=network`.
- **addons apply fails with "Kubernetes cluster unreachable".** The AWS CLI
  can't get a token: check `aws sts get-caller-identity`, and that your IP is
  in `api_allowed_cidrs`.
