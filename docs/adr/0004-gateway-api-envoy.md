# ADR 0004: Gateway API with Envoy Gateway behind an NLB

- Status: Accepted
- Date: 2026-12-13

## Context

The platform needs one entry point for MLflow, Grafana, KServe predictive
models and OpenAI-compatible vLLM endpoints, with weighted (90/10) canary
routing in Phase 4. The community ingress-nginx controller has been retired, so
new platforms should not start on it.

## Decision

- **AWS Load Balancer Controller** (EKS Pod Identity) provisions AWS load
  balancers from Kubernetes Services and Ingresses.
- **Envoy Gateway** implements the Kubernetes Gateway API. A small local chart
  (`platform/charts/platform-gateway`) creates:
  - a `GatewayClass` named `platform-envoy`
  - an `EnvoyProxy` that exposes Envoy through an internet-facing NLB in IP
    target mode
  - a shared `Gateway` (`platform-ingress/platform-gateway`, HTTP :80) that any
    namespace can attach `HTTPRoute`s to
- Controllers and the Envoy data plane run on the CPU system pool.

## Consequences

- KServe can use Gateway API for its routes, and canary traffic splitting is a
  weighted `backendRefs` list on an `HTTPRoute`.
- Envoy Gateway's AI Gateway extension (token-based rate limits, provider
  routing) is available later without changing controllers.
- One NLB costs about $0.0225/hour while the cluster is up.
  `create_public_gateway = false` skips it when port-forwarding is enough.
- TLS is not set up yet. Add an HTTPS listener with an ACM certificate (NLB
  TLS termination) or cert-manager before exposing anything that isn't a demo.
