# ml/ (Phase 3, days 31–45): training, evaluation and promotion

Planned:

- `train/`: a lightweight tabular or NLP classifier (for example scikit-learn
  or a small DistilBERT fine-tune) that logs params, metrics and the model to
  MLflow.
- `evaluate/`: an automated evaluation against a held-out set, with fixed
  quality thresholds.
- `ethics_gate/`: bias and fairness checks (for example demographic parity
  and equalized-odds gaps with Fairlearn), referencing the AI Ethics
  coursework. A failing gate blocks promotion and writes a report artifact.
- `promote/`: moves the MLflow registry alias (`staging` → `production`) only
  when evaluation and the ethics gate pass.
- Pipeline: GitHub Actions (or Argo Workflows on the cluster) running
  train → evaluate → gate → promote.
