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

## Prerequisites

Everything runs from a bash shell. On Windows that shell is **Ubuntu 24.04 on
WSL2**, with Docker Desktop providing the container engine for kind. macOS and
Linux users can skip to [Tools inside Ubuntu](#tools-inside-ubuntu) and use
their own package manager.

### Workstation

| Item | Requirement |
|---|---|
| Windows | Windows 10 22H2 (build 19045) or Windows 11 23H2 (build 22631) or later, 64-bit |
| CPU | 64-bit with SLAT; virtualization (Intel VT-x / AMD-V) enabled in BIOS/UEFI. Task Manager > Performance > CPU shows "Virtualization: Enabled" |
| Memory | 16 GB recommended (8 GB is Docker Desktop's minimum, but the 3-node kind cluster plus a browser will page) |
| Disk | About 40 GB free on the drive that holds the WSL2 virtual disk |
| WSL | WSL 2.1.5 or later (`wsl --version`) |
| Linux distro | Ubuntu 24.04 LTS |
| Container engine | Docker Desktop, WSL2 backend, integration enabled for Ubuntu-24.04 |

### 1. Install WSL2 and Ubuntu

In PowerShell **as Administrator**:

```powershell
wsl --install -d Ubuntu-24.04
wsl --update
wsl --set-default-version 2
```

Reboot if asked, then open **Ubuntu 24.04** from the Start menu and create your
Linux user. Check it from PowerShell:

```powershell
wsl -l -v          # Ubuntu-24.04   Running   2
```

Docker Desktop adds its own `docker-desktop` distro, and it can become the
default, so a plain `wsl` opens the wrong shell. Make Ubuntu the default, or
name it each time:

```powershell
wsl --set-default Ubuntu-24.04     # make Ubuntu the default for "wsl"
wsl -d Ubuntu-24.04                # or open Ubuntu explicitly
```

Every Linux command in this README runs in that Ubuntu shell.

Give WSL2 enough memory for kind. Create `%UserProfile%\.wslconfig`:

```ini
[wsl2]
memory=8GB
processors=4
swap=4GB
```

8 GB suits a 16 GB laptop; 6 GB is the practical floor for the kind cluster,
and 12–16 GB is better on a 32 GB machine.

Apply it with `wsl --shutdown` and reopen Ubuntu. With the WSL2 backend,
Docker Desktop takes its CPU and memory from these WSL limits, not from its
own settings page.

### 2. Install Docker Desktop (runs kind)

1. Install [Docker Desktop for Windows](https://docs.docker.com/desktop/setup/install/windows-install/)
   and choose **Use WSL 2 instead of Hyper-V** during setup.
2. Settings > General: **Use the WSL 2 based engine** is on.
3. Settings > Resources > WSL integration: turn on **Ubuntu-24.04**, then
   Apply & restart.
4. In Ubuntu, check that the engine answers:

   ```bash
   docker version                  # shows both Client and Server
   docker run --rm hello-world
   ```

Do not install a second Docker engine (`docker.io` or `docker-ce`) inside
Ubuntu; the Docker Desktop integration provides the `docker` command there.
Docker Desktop is free for personal use, education and small businesses;
larger companies need a paid subscription.

### 3. Tools inside Ubuntu

Run these in the Ubuntu shell, not in PowerShell.

**Base packages** (make, unzip, curl, jq, git, Python 3.12 with pip and venv,
PostgreSQL 16 client):

```bash
sudo apt update && sudo apt upgrade -y
sudo apt install -y make unzip curl jq git ca-certificates gnupg lsb-release \
  python3 python3-pip python3-venv postgresql-client
```

**AWS CLI v2:**

Run these in the Ubuntu shell, from your home folder (`cd ~`). `unzip` comes
with the base packages above; if it is missing, run `sudo apt install -y unzip` first.

```bash
cd ~
curl "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o "awscliv2.zip"
unzip -q awscliv2.zip
sudo ./aws/install
aws --version                   # aws-cli/2.x.x Python/3.x Linux/... exe/x86_64.ubuntu.24
rm -rf awscliv2.zip aws         # clean up the installer
```

To upgrade later, download and unzip again, then run
`sudo ./aws/install --update`. If `aws --version` shows `aws-cli/1.x`, remove
the old one with `sudo apt remove awscli` and open a new shell.

**Terraform ≥ 1.10** (needed for S3 native state locking), from the HashiCorp apt repo:

```bash
curl -fsSL https://apt.releases.hashicorp.com/gpg | sudo gpg --dearmor -o /usr/share/keyrings/hashicorp.gpg
echo "deb [signed-by=/usr/share/keyrings/hashicorp.gpg] https://apt.releases.hashicorp.com $(lsb_release -cs) main" \
  | sudo tee /etc/apt/sources.list.d/hashicorp.list
sudo apt update && sudo apt install -y terraform
terraform version
```

**kubectl 1.35** (matches EKS 1.35; kubectl supports one minor version either side):

```bash
curl -fsSL https://pkgs.k8s.io/core:/stable:/v1.35/deb/Release.key | sudo gpg --dearmor -o /usr/share/keyrings/kubernetes.gpg
echo "deb [signed-by=/usr/share/keyrings/kubernetes.gpg] https://pkgs.k8s.io/core:/stable:/v1.35/deb/ /" \
  | sudo tee /etc/apt/sources.list.d/kubernetes.list
sudo apt update && sudo apt install -y kubectl
kubectl version --client
```

**Helm 3:**

```bash
curl -fsSL https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash
helm version
```

**kind:**

```bash
curl -fsSLo /tmp/kind https://github.com/kubernetes-sigs/kind/releases/latest/download/kind-linux-amd64
sudo install -m 0755 /tmp/kind /usr/local/bin/kind
kind version
```

**Optional:** eksctl (quick EKS inspection), k9s (cluster TUI) and tflint (`make lint`):

```bash
curl -fsSL https://github.com/eksctl-io/eksctl/releases/latest/download/eksctl_Linux_amd64.tar.gz | sudo tar -xz -C /usr/local/bin eksctl
curl -fsSL https://github.com/derailed/k9s/releases/latest/download/k9s_Linux_amd64.tar.gz | sudo tar -xz -C /usr/local/bin k9s
curl -fsSL https://raw.githubusercontent.com/terraform-linters/tflint/master/install_linux.sh | bash
```

### 4. Tools for later phases

Install these when you reach the phase that uses them.

| Tool | Used in | Install |
|---|---|---|
| Velero CLI | Phase 2 backups, Phase 6 restores | see below |
| psql (PostgreSQL 16 client) | Phase 2 pgvector, Phase 6 restore checks | `postgresql-client` from the base packages |
| mc (MinIO client) | Phase 2 artifact storage | see below |
| Python 3.11+ with mlflow, scikit-learn, fairlearn | Phase 3 training, evaluation and ethics gate | project virtualenv, see below |
| k6 | Phase 4 load tests, Phase 5 SLO checks | see below |

```bash
# Velero CLI (latest release)
VELERO_VERSION=$(curl -fsSL https://api.github.com/repos/vmware-tanzu/velero/releases/latest | jq -r .tag_name)
curl -fsSL "https://github.com/vmware-tanzu/velero/releases/download/${VELERO_VERSION}/velero-${VELERO_VERSION}-linux-amd64.tar.gz" \
  | sudo tar -xz -C /usr/local/bin --strip-components=1 "velero-${VELERO_VERSION}-linux-amd64/velero"

# MinIO client
curl -fsSLo /tmp/mc https://dl.min.io/aistor/mc/release/linux-amd64/mc
sudo install -m 0755 /tmp/mc /usr/local/bin/mc

# k6 (Grafana apt repo)
sudo gpg --no-default-keyring --keyring /usr/share/keyrings/k6-archive-keyring.gpg \
  --keyserver hkp://keyserver.ubuntu.com:80 --recv-keys C5AD17C747E3415A3642D57D77C6C491D6AC1D69
echo "deb [signed-by=/usr/share/keyrings/k6-archive-keyring.gpg] https://dl.k6.io/deb stable main" \
  | sudo tee /etc/apt/sources.list.d/k6.list
sudo apt update && sudo apt install -y k6

# Python packages, in a virtualenv at the repo root (Ubuntu 24.04 ships Python 3.12)
python3 -m venv .venv && source .venv/bin/activate
pip install --upgrade pip
pip install mlflow scikit-learn fairlearn
```

### 5. Where to keep the repo, and line endings

- Clone into the Linux file system, for example `~/src`, **not** under
  `/mnt/c` or `/mnt/d`. Files on Windows drives are slow from WSL2 (Terraform
  and Helm read thousands of files), lose their execute bit, and can trip
  inotify-based tools. Open the folder from Windows at
  `\\wsl$\Ubuntu-24.04\home\<you>\src` or with `code .` from Ubuntu
  (VS Code + WSL extension).
- Keep LF line endings so bash scripts and the Makefile run:

  ```bash
  git config --global core.autocrlf input
  git config --global core.eol lf
  ```

  Set this before cloning. If you edit from Windows, use an editor that keeps
  LF (VS Code does by default for files that already use it).

### 6. Verify

From the repo root:

```bash
make check-tools          # required tools, versions, Docker engine, WSL location, autocrlf
make check-tools-all      # also velero, psql, mc, k6 and the .venv Python packages
```

Every line should read `OK`. `SKIP` lines are optional tools. Fix any `FAIL`
before running `make bootstrap`.

## How to run it, step by step

### 1. Install the tools

Follow [Prerequisites](#prerequisites), then check with `make check-tools`.

### 2. Prepare the AWS account

1. Sign in with the AWS CLI and check it works: `aws sts get-caller-identity`.
2. In Service Quotas (EC2, us-east-1), ask for at least **8 vCPUs** of
   "All G and VT Spot Instance Requests". New accounts often start at 0.
3. Optional: ask for the same on-demand quota ("Running On-Demand G and VT
   instances") as a fallback.

### 3. Clone the repo

```bash
mkdir -p ~/src && cd ~/src        # Linux file system, not /mnt/c or /mnt/d
git clone https://github.com/JagdishMane/mlops-platform-aws-eks-vllm.git
cd mlops-platform-aws-eks-vllm
make check-tools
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
| `make check-tools` / `check-tools-all` | Check workstation tools and versions |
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
scripts/              GPU scaling, leftover-resource check, prerequisite check
```

## Design decisions

- [ADR 0001](docs/adr/0001-monorepo.md): one monorepo
- [ADR 0002](docs/adr/0002-terraform-state-per-layer.md): separate Terraform state per layer
- [ADR 0003](docs/adr/0003-spot-gpu-node-group.md): tainted, scale-to-zero spot GPU node group
- [ADR 0004](docs/adr/0004-gateway-api-envoy.md): Gateway API with Envoy Gateway behind an NLB
- [Architecture diagrams](docs/architecture.md)
