# dr-drills/ (Phase 6, days 76–90): chaos, RTO/RPO and write-ups

Planned scenarios, each with a script, a timeline and measured results:

1. **GPU node failure**: terminate the spot GPU node during load. Measure time
   to a replacement node, time to model ready, and errors seen by clients.
2. **Corrupted vector DB**: corrupt or drop pgvector data. Restore from the
   latest PostgreSQL backup and Velero snapshot. Measure RTO and RPO (data
   lost since the last good backup).
3. **Full cluster loss**: `make down` then rebuild from Terraform, Velero
   (CRDs, InferenceServices, registry) and database backups.

Results go in `results/<date>-<scenario>.md` with RTO/RPO targets versus
actuals. The write-ups go in `docs/posts/`.
