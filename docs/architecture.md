# Architecture

## Phase 1: infrastructure (this release)

```mermaid
flowchart TB
  dev([Laptop: terraform, kubectl, make]) -->|HTTPS, allow-listed CIDR| api

  subgraph aws[AWS us-east-1]
    s3state[(S3: Terraform state<br/>bootstrap, persistent)]
    budgets[[AWS Budgets alerts]]

    subgraph vpc[VPC 10.40.0.0/16 across 3 AZs]
      subgraph pub[Public subnets]
        nat[NAT gateway x1]
        nlb[NLB from LB controller]
      end
      subgraph priv[Private subnets]
        subgraph sys[CPU system pool: on-demand t3.large x2]
          core[CoreDNS, metrics-server]
          lbc[AWS LB Controller]
          eg[Envoy Gateway + Envoy proxy]
          gpuop[GPU Operator, NFD master]
        end
        subgraph gpu[GPU pool: spot g5/g6/g4dn, 0 to 2 nodes<br/>taint nvidia.com/gpu:NoSchedule]
          dp[NVIDIA device plugin]
          dcgm[DCGM exporter :9400]
          gfd[GPU Feature Discovery]
        end
      end
      s3ep[S3 gateway endpoint]
    end
    api[EKS control plane 1.35]
  end

  user([Clients]) --> nlb --> eg
  api --- sys
  api --- gpu
  priv --> s3ep
  priv --> nat
```

## Terraform layers

```mermaid
flowchart LR
  b[bootstrap<br/>local state] -->|creates bucket| n
  n[live/network] -->|remote state| e[live/eks]
  e -->|remote state| a[live/addons]
  n -->|remote state| a
  a -.->|Phase 2| d[live/data]
  m1[modules/network] --> n
  m2[modules/eks-cluster] --> e
  m3[modules/gpu-operator] --> a
  m4[modules/ingress] --> a
```

`make up` applies left to right; `make down` destroys right to left.

## Target platform (end of Phase 6)

```mermaid
flowchart LR
  subgraph ci[GitHub Actions / Argo Workflows]
    train[Train] --> eval[Evaluate + bias gate] --> promote[Promote alias]
  end
  promote --> mlflow[(MLflow registry)]
  mlflow --> kserve[KServe InferenceService<br/>90/10 canary]
  mlflow --> vllm[vLLM on spot GPU<br/>OpenAI-compatible]
  gw[Envoy Gateway] --> kserve
  gw --> vllm
  pg[(PostgreSQL + pgvector)] --- mlflow
  minio[(S3 / MinIO artifacts)] --- mlflow
  prom[Prometheus + Grafana<br/>TTFT, ITL, queue time, KV cache] -.scrape.-> vllm
  prom -.scrape.-> dcgm[DCGM exporter]
  velero[Velero + DB backups] -.snapshots.-> pg
  velero -.-> minio
```

Diagrams are Mermaid so they render on GitHub and stay diff-able. Export
polished versions for posts into `docs/diagrams/`.
