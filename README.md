# mlops-platform-aws-eks-vllm

An end-to-end MLOps and LLM-serving platform on AWS: Terraform-provisioned EKS
with spot GPU node pools, a data, registry and backup foundation, CI/CD with an
ethics gate, KServe + vLLM serving, LLM SLO observability, and a measured
disaster-recovery drill.

The platform is **ephemeral by design**: develop on a local kind cluster, run
`make up` for cloud sessions and `make down` afterwards. See
[docs/cost.md](docs/cost.md) for the cost model.

## Technical specifications

| Area | Specification |
|---|---|
| Cloud and region | AWS, `us-east-1` (set in `infra/env/dev.tfvars`) |
| Infrastructure as code | Terraform ≥ 1.10, AWS provider 6.x, Helm provider 3.x, Kubernetes provider 3.x |
| Terraform state | S3 bucket, versioned and encrypted, S3 native locking (`use_lockfile`), one state file per layer |
| Network | VPC `10.40.0.0/16` over 3 AZs; private /19 subnets for nodes, public /22 subnets for load balancers; one shared NAT gateway; S3 gateway endpoint |
| Kubernetes | Amazon EKS 1.35, API authentication mode, EKS Pod Identity for workload IAM |
| CPU system pool | Managed node group, on-demand `t3.large`, 2–3 nodes, AL2023 AMI, label `platform.mlops/node-role=system` |
| GPU pool | Managed node group, **spot** `g5.xlarge` (A10G 24 GB), `g6.xlarge` (L4 24 GB), `g4dn.xlarge` (T4 16 GB); 0–2 nodes, starts at 0; AL2023 NVIDIA AMI; 150 GB gp3 root; taint `nvidia.com/gpu=true:NoSchedule`; label `platform.mlops/node-role=gpu` |
| EKS add-ons | VPC CNI, kube-proxy, CoreDNS, EKS Pod Identity Agent, EBS CSI driver |
| GPU software | NVIDIA GPU Operator v26.7.3 (device plugin, DCGM exporter, GPU Feature Discovery, NFD); driver and container toolkit come from the AMI |
| Ingress | Kubernetes Gateway API via Envoy Gateway v1.10, exposed by an internet-facing NLB from the AWS Load Balancer Controller v3.7 |
| Storage | Default StorageClass `gp3` (EBS CSI, encrypted, `WaitForFirstConsumer`) |
| Cost guardrails | AWS Budgets alerts at about $50 / $100 / $150 per month, GPU pool at 0 by default, leftover-resource check after teardown |
| CI | GitHub Actions: `terraform fmt`, `terraform validate`, `tflint`, `helm lint` (no cloud credentials) |

## Infrastructure components

### Built (Phase 1)

| Component | Where | Purpose |
|---|---|---|
| State bucket and budgets | `infra/bootstrap` | Remote state for every layer and monthly cost alerts. Applied once and kept. |
| Network | `infra/live/network`, `infra/modules/network` | VPC, subnets tagged for load balancers and Karpenter, NAT, S3 endpoint |
| EKS cluster | `infra/live/eks`, `infra/modules/eks-cluster` | Control plane, CPU system pool, spot GPU pool, EKS add-ons, EBS CSI IAM role |
| GPU Operator + DCGM exporter | `infra/modules/gpu-operator`, `platform/gpu-operator/values.yaml` | Exposes `nvidia.com/gpu` to the scheduler and GPU metrics on `:9400/metrics` |
| AWS Load Balancer Controller | `infra/modules/ingress` | Creates NLBs and ALBs from Kubernetes Services and Ingresses |
| Envoy Gateway + shared Gateway | `infra/modules/ingress`, `platform/charts/platform-gateway` | Gateway API entry point `platform-ingress/platform-gateway` for all HTTP routes |
| metrics-server | `infra/live/addons` | Resource metrics for HPA and `kubectl top` |
| Scheduling policy | `docs/scheduling-policy.md` | Taints, tolerations and node affinity rules for every workload |

### Planned

| Phase | Components |
|---|---|
| 2. Storage, DB and DR | PostgreSQL + pgvector, S3/MinIO artifact storage, MLflow tracking and registry, Velero scheduled backups, automated database backups |
| 3. MLOps CI/CD | Training pipeline (GitHub Actions or Argo Workflows), MLflow logging, automated evaluation, bias/ethics gate, registry alias promotion |
| 4. Serving | KServe predictive InferenceService, vLLM LLM service with a quantized open-weight model, OpenAI-compatible API, 90/10 canary, request-based autoscaling |
| 5. Observability | kube-prometheus-stack, vLLM and DCGM scraping, Grafana dashboard for TTFT, inter-token latency, queue time and KV cache usage, drift job, burn-rate alerts |
| 6. DR drill | GPU node failure and corrupted vector DB scenarios, restore from Velero and database backups, measured RTO and RPO, write-ups |

## How to run it, step by step

### 1. Install the tools

- AWS CLI v2, Terraform ≥ 1.10, kubectl, Helm 3, make and bash
- Optional for local work: Docker and kind
- On Windows, run everything from WSL2 (Ubuntu)

### 2. Prepare the AWS account

1. Sign in with the AWS CLI and check it works: `aws sts get-caller-identity`.
2. In Service Quotas (EC2, us-east-1), ask for at least **8 vCPUs** of
   "All G and VT Spot Instance Requests". New accounts often start at 0.
3. Optional: ask for the same on-demand quota ("Running On-Demand G and VT
   instances") as a fallback.

### 3. Clone the repo

```bash
git clone https://github.com/JagdishMane/mlops-platform-aws-eks-vllm.git
cd mlops-platform-aws-eks-vllm
make help
```

### 4. Create the state bucket and budget alerts (once)

```bash
make bootstrap BUDGET_EMAIL=you@example.com
```

This writes `infra/backend.hcl`. Confirm the AWS Budgets email you receive.

### 5. Restrict the Kubernetes API to your IP

```bash
echo "api_allowed_cidrs = [\"$(curl -s https://checkip.amazonaws.com)/32\"]" > infra/live/eks/terraform.tfvars
```

### 6. Check the plan (optional)

```bash
make plan LAYER=network
```

### 7. Bring the platform up

```bash
make up        # network -> eks -> addons, then updates your kubeconfig
make status    # 2 system nodes Ready, add-on pods Running, Gateway programmed
```

### 8. Start a GPU node and test it

```bash
make gpu-on                                         # one spot GPU node
kubectl apply -f platform/examples/gpu-smoke-test.yaml
kubectl logs -f job/gpu-smoke-test                  # nvidia-smi output
kubectl apply -f platform/examples/scheduling-demo.yaml
kubectl get pods -o wide -l demo=scheduling         # pods land on the right pools
```

### 9. Stop the GPU node when you're done with it

```bash
make gpu-off
```

### 10. Tear everything down

```bash
make down      # addons -> eks -> network, then lists anything still billing
```

The state bucket and budget stay. Run `make up` again for the next session.

### Local practice without cloud cost

```bash
make kind-up                                        # kind cluster with a tainted fake "gpu" node
kubectl apply -f platform/examples/scheduling-demo.yaml
make kind-down
```

Troubleshooting and post-deploy checks are in
[docs/runbooks/phase1-up-down.md](docs/runbooks/phase1-up-down.md).

## Make targets

| Target | What it does |
|---|---|
| `make bootstrap BUDGET_EMAIL=...` | Create the state bucket and budget alerts |
| `make up` / `make down` | Create or destroy all layers in order |
| `make down-keep-network` | Destroy addons and EKS, keep the VPC |
| `make plan LAYER=x` / `apply` / `destroy` | Run one layer (`network`, `eks`, `addons`) |
| `make gpu-on GPU_NODES=n` / `make gpu-off` | Scale the spot GPU pool |
| `make kubeconfig` / `make status` | Point kubectl at the cluster / show nodes, GPUs, add-ons |
| `make leftovers` | List load balancers, volumes, IPs, NAT gateways and snapshots that keep billing |
| `make fmt` / `validate` / `lint` | Terraform formatting, validation and tflint |
| `make kind-up` / `kind-down` | Local kind cluster |

## Repository layout

```
infra/
  bootstrap/          S3 state bucket + AWS Budgets (local state, applied once)
  env/dev.tfvars      shared settings: region, project, environment
  live/               one Terraform root and state per layer
    network/          VPC, subnets, NAT gateway, S3 endpoint
    eks/              EKS cluster, system pool, spot GPU pool, EKS add-ons
    addons/           GPU Operator, LB controller, Envoy Gateway, metrics-server, gp3
    data/             Phase 2
  modules/            reusable modules: network, eks-cluster, gpu-operator, ingress
platform/             Helm values and local charts for cluster add-ons
ml/                   Phase 3: training, evaluation, ethics gate, promotion
serving/              Phase 4: KServe, vLLM, canary, autoscaling
observability/        Phase 5: dashboards, alerts, drift
dr-drills/            Phase 6: failure scenarios, restores, RTO/RPO results
docs/                 ADRs, architecture, scheduling policy, cost, runbooks, posts
local/kind/           local kind cluster that mirrors the node pools
scripts/              GPU scaling, leftover-resource check
```

## Design decisions

- [ADR 0001](docs/adr/0001-monorepo.md): one monorepo
- [ADR 0002](docs/adr/0002-terraform-state-per-layer.md): separate Terraform state per layer
- [ADR 0003](docs/adr/0003-spot-gpu-node-group.md): tainted, scale-to-zero spot GPU node group
- [ADR 0004](docs/adr/0004-gateway-api-envoy.md): Gateway API with Envoy Gateway behind an NLB
- [Architecture diagrams](docs/architecture.md)
