# ADR 0003: Secrets from AWS Secrets Manager through External Secrets

- Status: accepted
- Date: 2026-12-17

## Context
Passwords for MySQL users, ClickHouse, Grafana and the app's `SECRET_KEY` must not be in
git, images, Terraform state or CI logs, and must be rotatable.

## Decision
- Terraform creates only the *containers* in Secrets Manager (`dv-dinmukhamed-suleim-3523/<name>`).
- `ops/seed-secrets.sh` writes random values (24 chars, upper/lower/digit, matches the
  15-char policy) straight to Secrets Manager.
- External Secrets Operator syncs them into Kubernetes Secrets every hour (or on demand),
  authenticating with the node role. Pods read env vars or files (`*_FILE`).
- Rotation: `ops/rotate-db-password.sh` (new value → `ALTER USER` → force sync →
  rolling restart → old password rejected).

## Consequences
- + No long-lived key anywhere; gitleaks stays clean.
- − Every pod on a node can use the node role; acceptable for a 2-node lab, would use
  IRSA/pod identity on EKS.
