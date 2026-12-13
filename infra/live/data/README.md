# Layer 4: data (Phase 2, days 16–30)

Planned contents:

- **PostgreSQL with pgvector** (CloudNativePG operator or the Bitnami chart) on
  the gp3 StorageClass. It holds RAG embeddings and the MLflow backend store.
- **Object storage**: an S3 bucket for MLflow artifacts and model weights
  (MinIO in the cluster as the local/kind equivalent), accessed with EKS Pod
  Identity.
- **MLflow** tracking server and model registry behind the shared Gateway.
- **Velero** with scheduled backups of namespaces, CRDs and EBS snapshots,
  plus automated logical database backups (`pg_dump` CronJob or CNPG
  `ScheduledBackup` to S3).

Design rule: backup buckets go in a separate root (for example
`infra/live/backup-storage`) that `make down` never destroys, so a full
cluster rebuild can restore from them. That is the core of the Phase 6 drill.
