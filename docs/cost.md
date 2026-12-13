# Cost model and guardrails

Approximate us-east-1 prices (December 2026). Check the
[AWS Pricing Calculator](https://calculator.aws/) and the spot price history
before a load test; spot prices move.

## What Phase 1 costs per hour while it's up

| Item | Hourly | Notes |
|---|---|---|
| EKS control plane | $0.10 | standard support; extended support is $0.60 |
| 2× t3.large system nodes | ~$0.17 | on demand |
| NAT gateway | ~$0.045 + $0.045/GB | one, shared across AZs |
| NLB (Envoy Gateway) | ~$0.0225 + LCU | set `create_public_gateway = false` to skip |
| EBS gp3 root volumes | ~$0.01 | 2× 20 GB + GPU 150 GB while running |
| **Baseline, no GPU** | **≈ $0.35/hour** | about $8.40 for a 24 h day |
| g5.xlarge spot (A10G 24 GB) | ~$0.35–0.50 | on demand ~$1.01 |
| g6.xlarge spot (L4 24 GB) | ~$0.30–0.45 | on demand ~$0.80 |
| g4dn.xlarge spot (T4 16 GB) | ~$0.20 | on demand ~$0.53 |

## Persistent costs (survive `make down`)

- S3 state bucket: cents per month.
- From Phase 2: backup bucket and Velero/EBS snapshots. Snapshots are
  $0.05/GB-month; prune old ones.
- CloudWatch log group: 7-day retention, deleted with the cluster.

## 90-day budget

| Usage pattern | Monthly | 90 days |
|---|---|---|
| Left running 24/7 with one GPU | $800–1,500 | don't |
| ~40 cluster hours + ~20 GPU hours/month | $60–150 | **$200–450** |
| Extra for Phase 4–6 load tests and DR drill | | +~$100 |

## Guardrails in this repo

1. `make bootstrap BUDGET_EMAIL=...` creates a $150/month budget with alerts at
   33 %, 66 % and 100 % (≈ $50 / $100 / $150) plus a forecast alert.
2. The GPU pool defaults to 0 nodes; `make gpu-on` and `make gpu-off` are
   explicit.
3. `make down` destroys every layer and then runs `make leftovers`, which lists
   load balancers, unattached EBS volumes, idle Elastic IPs, NAT gateways and
   snapshots that would keep billing.
4. An S3 gateway endpoint keeps image pulls and model downloads from S3 off the
   NAT gateway's per-GB charge.
5. No customer-managed KMS key for the cluster: it would cost $1/month and
   leave a key pending deletion on every destroy.

## Day-1 checklist

- [ ] Service Quotas → EC2 → "All G and VT Spot Instance Requests": ask for
      at least 8 vCPUs in us-east-1 (new accounts often have 0).
- [ ] Same for "Running On-Demand G and VT instances" if you want the
      on-demand fallback.
- [ ] `make bootstrap BUDGET_EMAIL=you@example.com` and confirm the SNS email.
- [ ] Turn on Cost Explorer and tag-based cost allocation for `Project`.
