# serving/ (Phase 4, days 46–60): KServe and vLLM

Planned:

- KServe installed with Gateway API routing through
  `platform-ingress/platform-gateway`.
- A predictive `InferenceService` for the Phase 3 classifier, pulled from the
  MLflow registry alias.
- An LLM service backed by vLLM serving a quantized open-weight model
  (for example an 8B AWQ model on a 24 GB A10G/L4), with an OpenAI-compatible
  `/v1/chat/completions` endpoint.
- 90/10 canary traffic splitting.
- Request-based autoscaling with cooldowns tuned to the measured GPU node
  start time from Phase 1 (`make gpu-on` timing).
- GPU pods follow [docs/scheduling-policy.md](../docs/scheduling-policy.md).
