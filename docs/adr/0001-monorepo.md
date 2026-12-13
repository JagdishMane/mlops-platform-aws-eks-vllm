# ADR 0001: One monorepo for the whole platform

- Status: Accepted
- Date: 2026-12-13

## Context

The project has six phases (infrastructure, data and backup, ML CI/CD,
serving, observability, DR drill) that build on each other. The DR drill in
Phase 6 touches every layer: Terraform, Kubernetes CRDs, PostgreSQL/pgvector,
the MLflow registry and object storage. The repo is also a portfolio piece that
reviewers will read in a few minutes.

## Decision

Use one repository, `mlops-platform-aws-eks-vllm`, with a top-level folder per concern
(`infra/`, `platform/`, `ml/`, `serving/`, `observability/`, `dr-drills/`,
`docs/`). Tag a release at the end of each phase (`v0.1.0` … `v0.6.0`).

## Consequences

- Reviewers see the whole platform, and how the pieces connect, in one place.
- Shared Terraform modules, Helm values, CI workflows and conventions (labels,
  taints, naming) are defined once.
- A change that spans layers (for example, a new GPU label used by serving) is
  one pull request.
- CI must be path-filtered so a docs change doesn't run Terraform checks.
- If one part ever needs its own release cycle (for example, a reusable
  Terraform module), it can be split out later with `git subtree split`.
