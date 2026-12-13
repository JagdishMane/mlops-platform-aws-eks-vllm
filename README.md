# mlops-platform-aws

An end-to-end MLOps and LLM-serving platform on AWS, built in six phases over
90 days: Terraform-provisioned EKS with spot GPU pools, a data, registry and
backup foundation, CI/CD with an ethics gate, KServe + vLLM serving, LLM SLO
observability, and a measured disaster-recovery drill.

The platform is **ephemeral by design**: develop on a local kind cluster,
`make up` for cloud sessions, `make down` afterwards. The whole 90 days is
budgeted at about $200–450 (see [docs/cost.md](docs/cost.md)).

## Roadmap

| Phase | Days | Focus | Status | Tag |
|---|---|---|---|---|
| 1 | 1–15 | **IaC and node pools**: VPC, EKS, CPU system pool, tainted spot GPU pool, NVIDIA GPU Operator + DCGM exporter, Gateway API ingress | 🟡 code ready, not yet applied | `v0.1.0` |
| 2 | 16–30 | **Storage, DB and DR**: PostgreSQL + pgvector, S3/MinIO, MLflow, Velero schedules, automated DB backups | ⚪ planned | `v0.2.0` |
| 3 | 31–45 | **MLOps CI/CD**: train a classifier, log to MLflow, evaluation + bias/ethics gate, promote registry alias | ⚪ planned | `v0.3.0` |
| 4 | 46–60 | **Serving and traffic splitting**: KServe predictive + vLLM LLM service, OpenAI-compatible API, 90/10 canary, autoscaling for slow GPU starts | ⚪ planned | `v0.4.0` |
| 5 | 61–75 | **Observability and alerts**: kube-prometheus-stack, vLLM + DCGM metrics, TTFT / ITL / queue time / KV cache dashboard, drift job, burn-rate alerts | ⚪ planned | `v0.5.0` |
| 6 | 76–90 | **Chaos, RTO/RPO and portfolio**: GPU node failure + corrupted vector DB, restore, measured RTO/RPO, write-ups | ⚪ planned | `v0.6.0` |

## Repository layout

```
infra/
  bootstrap/          S3 state bucket + AWS Budgets (local state, applied once)
  env/dev.tfvars      shared settings: region, project, environment
  live/               one Terraform root and state per layer
    network/          VPC, 3 AZs, single NAT gateway, S3 endpoint
    eks/              EKS 1.35, system pool, spot GPU pool, EKS add-ons
    addons/           GPU Operator, LB controller, Envoy Gateway, metrics-server, gp3
    data/             Phase 2
  modules/            reusable modules: network, eks-cluster, gpu-operator, ingress
platform/             Helm values and local charts for cluster add-ons
  gpu-operator/       values.yaml for the NVIDIA GPU Operator
  charts/             platform-gateway (GatewayClass, EnvoyProxy, Gateway)
  examples/           GPU smoke test, scheduling demo
ml/                   Phase 3: training, evaluation, ethics gate, promotion
serving/              Phase 4: KServe, vLLM, canary, autoscaling
observability/        Phase 5: dashboards, alerts, drift
dr-drills/            Phase 6: failure scenarios, restore scripts, RTO/RPO results
docs/
  adr/                architecture decision records
  architecture.md     diagrams (Mermaid)
  scheduling-policy.md  taints, tolerations, node affinity contract
  cost.md             cost model and guardrails
  runbooks/           step-by-step operations
  posts/              technical write-ups
local/kind/           local kind cluster that mirrors the node pool contract
scripts/              GPU scaling, leftover-resource check
```

## Quick start

Prerequisites: AWS CLI v2 signed in, Terraform ≥ 1.10, kubectl, helm, make.
On Windows, use WSL2.

```bash
# once
make bootstrap BUDGET_EMAIL=you@example.com

# each cloud session
make up            # network -> eks -> addons, GPU pool at 0
make gpu-on        # one spot GPU node
kubectl apply -f platform/examples/gpu-smoke-test.yaml
make gpu-off
make down          # destroy everything, then check for billable leftovers
```

`make help` lists every target. Full steps and troubleshooting are in
[docs/runbooks/phase1-up-down.md](docs/runbooks/phase1-up-down.md).

**Before the first `make up`:** ask AWS for a spot "G and VT" vCPU quota of at
least 8 in us-east-1. New accounts often start at 0.

## Design decisions

- [ADR 0001](docs/adr/0001-monorepo.md): one monorepo
- [ADR 0002](docs/adr/0002-terraform-state-per-layer.md): separate Terraform state per layer
- [ADR 0003](docs/adr/0003-spot-gpu-node-group.md): tainted, scale-to-zero spot GPU node group
- [ADR 0004](docs/adr/0004-gateway-api-envoy.md): Gateway API with Envoy Gateway behind an NLB

## What makes this more than a tutorial

- **LLM latency decomposed**: queue, prefill and decode measured separately,
  with alerts on `vllm:request_queue_time_seconds` and
  `vllm:kv_cache_usage_perc > 0.9`.
- **Disaster recovery for AI state**: restoring the vector DB, model registry
  and Kubernetes CRDs under failure, with measured RTO and RPO.
- **Cost-conscious design**: spot GPUs that scale to zero, ephemeral clusters,
  budgets and leftover checks built into the workflow.
