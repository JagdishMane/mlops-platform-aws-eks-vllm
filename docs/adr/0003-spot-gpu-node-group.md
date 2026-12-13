# ADR 0003: Tainted, scale-to-zero spot GPU managed node group

- Status: Accepted
- Date: 2026-12-13

## Context

A single-GPU instance with 24 GB (enough for a quantized 7–8B model in vLLM)
costs about $1.00/hour on demand (g5.xlarge). The project needs perhaps 20 GPU
hours a month, mostly for serving tests, load tests and the DR drill. GPU nodes
must never be used by ordinary workloads, and must cost nothing when idle.

## Decision

- One EKS **managed node group** for GPUs, separate from the CPU system pool.
- **Spot** capacity with three instance types (g5.xlarge A10G, g6.xlarge L4,
  g4dn.xlarge T4) to widen the spot pools EKS can draw from.
- `min = 0`, `desired = 0` by default. `make gpu-on` / `make gpu-off` change
  the desired size through the EKS API; the Terraform module ignores
  `desired_size` changes, so there's no drift.
- Taint `nvidia.com/gpu=true:NoSchedule`, label `platform.mlops/node-role=gpu`.
- AMI type `AL2023_x86_64_NVIDIA`: the NVIDIA driver and container toolkit
  come with the AMI, and the GPU Operator only adds the device plugin, DCGM
  exporter, GPU Feature Discovery and validation.

## Alternatives considered

- **Karpenter**: better bin-packing and true scale-from-zero on pending pods.
  It adds a controller, IAM, an SQS interruption queue and NodePool tuning.
  It's a good Phase 4 upgrade once request-driven autoscaling matters (see the
  GPU autoscaling trade-offs post), so the private subnets already carry the
  `karpenter.sh/discovery` tag.
- **Cluster Autoscaler**: works with managed node groups but needs ASG tags for
  scale-from-zero with taints and labels. Manual scaling is enough for Phase 1.
- **On-demand GPUs**: about 2–3× the cost. Kept as a switch
  (`gpu_capacity_type = "ON_DEMAND"`) for load tests where a spot reclaim
  would spoil the numbers.
- **Operator-managed driver**: needed on generic AMIs, but slower node start-up
  and an extra moving part. The EKS NVIDIA AMI is the supported path.

## Consequences

- New AWS accounts often have a spot G and VT vCPU quota of 0. Ask for at least
  8 vCPUs ("All G and VT Spot Instance Requests") on day 1.
- Spot can be reclaimed with two minutes' notice. Workloads follow the rules
  in `docs/scheduling-policy.md`.
- A GPU node takes about 3–6 minutes from `gpu-on` to an allocatable
  `nvidia.com/gpu`. That number is what the Phase 4 autoscaling cooldown has to
  cover.
