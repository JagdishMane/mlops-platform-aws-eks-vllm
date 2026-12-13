# observability/ (Phase 5, days 61–75): LLM SLOs, drift and alerts

Planned:

- kube-prometheus-stack on the system pool. Once its CRDs exist, set
  `enable_service_monitor = true` in `infra/live/addons/main.tf` so the GPU
  Operator creates the DCGM exporter ServiceMonitor.
- Scrape vLLM `/metrics` and DCGM GPU metrics.
- Grafana dashboard: time to first token (TTFT), inter-token latency,
  `vllm:request_queue_time_seconds` (earliest saturation signal),
  `vllm:kv_cache_usage_perc`, GPU utilization and memory.
- Scheduled data and embedding drift job.
- Multi-window burn-rate alerts for the latency and availability SLOs, plus
  `vllm:kv_cache_usage_perc > 0.9`.
