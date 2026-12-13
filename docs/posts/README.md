# Technical posts

Planned for Phase 6:

1. GPU autoscaling trade-offs on EKS: spot vs on-demand, managed node groups
   vs Karpenter, and the cold-start numbers measured in this project.
2. Decomposing vLLM latency: queue, prefill and decode, and why
   `vllm:request_queue_time_seconds` is the earliest saturation signal.
3. Disaster recovery for AI state: restoring vector databases, model
   registries and Kubernetes CRDs, with measured RTO and RPO.
