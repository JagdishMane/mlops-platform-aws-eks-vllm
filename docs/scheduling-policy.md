# Node pools, taints, tolerations and affinity

This is the scheduling contract every phase follows. Terraform creates the
labels and taints (`infra/modules/eks-cluster`), and every Helm values file and
manifest in this repo uses them.

## Node pools

| Pool | Node group | Capacity | Instances | Size (min/max/desired) | Label `platform.mlops/node-role` | Taint |
|---|---|---|---|---|---|---|
| CPU system | `system` | On-demand | t3.large | 2 / 3 / 2 | `system` | none |
| GPU | `gpu` | **Spot** | g5.xlarge, g6.xlarge, g4dn.xlarge | 0 / 2 / **0** | `gpu` | `nvidia.com/gpu=true:NoSchedule` |

Extra labels on GPU nodes:

- `platform.mlops/capacity=spot` (or `on_demand`)
- `platform.mlops/accelerator=nvidia`
- Added by GPU Feature Discovery once the node joins: `nvidia.com/gpu.product`
  (for example `NVIDIA-A10G`, `NVIDIA-L4`, `Tesla-T4`), `nvidia.com/gpu.memory`,
  `nvidia.com/gpu.count`, `nvidia.com/cuda.driver.major`
- Added by EKS: `eks.amazonaws.com/capacityType=SPOT`,
  `node.kubernetes.io/instance-type`

## Rules

1. **The GPU pool is tainted, the system pool is not.** A pod with no
   toleration can never use a GPU node, so a stray Deployment can't keep a
   $1/hour node busy or stop it scaling down.
2. **A toleration is permission, not placement.** A GPU workload needs all
   three of these:
   - a toleration for `nvidia.com/gpu:NoSchedule`
   - a *required* node affinity on `platform.mlops/node-role=gpu`
   - `resources.limits["nvidia.com/gpu"]: 1`
3. **Platform control planes pin to the system pool** with
   `nodeSelector: {platform.mlops/node-role: system}`: CoreDNS, the GPU
   Operator, NFD master, the AWS Load Balancer Controller, Envoy Gateway,
   metrics-server, and later MLflow, PostgreSQL, MinIO, Prometheus and Velero.
4. **Node agents tolerate the taint** so they run everywhere: the GPU Operator
   operands (device plugin, DCGM exporter, GFD, validator), NFD workers, and
   later node-exporter and the Velero node agent.
5. **Pick a GPU model with affinity on GFD labels, not instance types.** For
   example, vLLM with an 8B AWQ model needs 24 GB, so it requires
   `nvidia.com/gpu.memory` > 20000 (A10G or L4) and stays off T4s.
6. **Spot means interruptible.** GPU workloads must tolerate restarts:
   - model weights come from S3/MinIO (or a cache), never only from local disk
   - InferenceServices run at least 2 replicas once a canary is involved,
     or accept the downtime during load tests
   - training jobs checkpoint to S3 and use `backoffLimit`

## Templates

### GPU inference or training pod

```yaml
spec:
  tolerations:
    - key: nvidia.com/gpu
      operator: Exists
      effect: NoSchedule
  affinity:
    nodeAffinity:
      requiredDuringSchedulingIgnoredDuringExecution:
        nodeSelectorTerms:
          - matchExpressions:
              - key: platform.mlops/node-role
                operator: In
                values: ["gpu"]
              # Optional: 24 GB class GPUs only (A10G / L4)
              - key: nvidia.com/gpu.memory
                operator: Gt
                values: ["20000"]
  containers:
    - name: model
      resources:
        limits:
          nvidia.com/gpu: 1
```

### Platform service (CPU only)

```yaml
spec:
  nodeSelector:
    platform.mlops/node-role: system
```

### Node agent (DaemonSet that must run on every node)

```yaml
spec:
  template:
    spec:
      tolerations:
        - key: nvidia.com/gpu
          operator: Exists
          effect: NoSchedule
```

## Why not `nodeSelector` for GPU pods?

`nodeSelector: {platform.mlops/node-role: gpu}` works, but required node
affinity also lets you add the `nvidia.com/gpu.memory` and
`nvidia.com/gpu.product` expressions above, and switch to
`preferredDuringScheduling` for workloads that can fall back. Use affinity for
GPU workloads and `nodeSelector` for the simple "system pool" case.

## Verifying

```bash
make gpu-on
kubectl get nodes -L platform.mlops/node-role,eks.amazonaws.com/capacityType,nvidia.com/gpu.product
kubectl describe node -l platform.mlops/node-role=gpu | grep -A2 Taints
kubectl apply -f platform/examples/gpu-smoke-test.yaml && kubectl logs -f job/gpu-smoke-test
kubectl apply -f platform/examples/scheduling-demo.yaml && kubectl get pods -o wide -l demo=scheduling
make gpu-off
```

`platform/examples/scheduling-demo.yaml` also runs on the local kind cluster
(`make kind-up`), which has the same labels and taint on a fake "gpu" worker.
