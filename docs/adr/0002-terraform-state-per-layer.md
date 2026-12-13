# ADR 0002: Separate Terraform root modules and state per layer

- Status: Accepted
- Date: 2026-12-13

## Context

The cluster is ephemeral: it is created for cloud sessions and destroyed
afterwards to keep the budget around $200–450 for 90 days. Some state must
survive those cycles (the state bucket itself, and from Phase 2 the backup
bucket and Velero backups). One big Terraform root would make every `destroy`
all-or-nothing and every `plan` slow.

## Decision

- `infra/bootstrap/`: local state. Creates the S3 state bucket (versioned,
  encrypted, `prevent_destroy`) and AWS Budgets alerts. Applied once.
- `infra/live/<layer>/`: one root per layer, each with its own state key
  `layers/<layer>/terraform.tfstate` in that bucket:
  1. `network`: VPC, subnets, single NAT gateway, S3 gateway endpoint
  2. `eks`: control plane, CPU system pool, spot GPU pool, EKS add-ons
  3. `addons`: Helm releases (GPU Operator, LB controller, Envoy Gateway,
     metrics-server) and the default StorageClass
  4. `data` (Phase 2): PostgreSQL/pgvector, object storage, MLflow, Velero.
     Backup buckets will live in a layer that `make down` does not destroy.
- Layers read each other's outputs with `terraform_remote_state`.
- Reusable code lives in `infra/modules/` and is versioned with the repo.
- Locking uses S3 native lockfiles (`use_lockfile = true`), so there is no
  DynamoDB table.

## Consequences

- `make down` destroys in reverse order (addons → eks → network), so
  Kubernetes-created load balancers are deleted while the controller still
  runs, before the VPC goes.
- A broken add-on can be fixed by re-applying one small layer.
- The GPU or cluster layer can be destroyed without touching backups, which is
  exactly what the Phase 6 DR drill needs.
- Cross-layer outputs are a contract: renaming an output needs a coordinated
  change.
