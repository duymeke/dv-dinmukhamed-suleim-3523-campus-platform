# ADR 0005: CD through SSM Run Command with short-lived credentials

- Status: accepted
- Date: 2026-12-18

## Context
The k3s API is private (no public IP, no SSH). Learner Lab cannot create an IAM OIDC
provider/role for GitHub, so the usual keyless OIDC deploy is not possible.

## Decision
- Merge to `main`: build, push `<ECR>:<git sha>`, then `ops/ssm-rollout.sh` asks the k3s
  server via **SSM Run Command** to patch the image and wait for the rollout; smoke test
  through the ALB (environment `staging`).
- Tag `vX.Y.Z`: re-tag the already-tested image (no rebuild), **manual approval**
  (environment `production`), roll out, GitHub Release.
- Credentials: the lab's **session** credentials (~4 h) as repository secrets.
- One concurrency queue per ref (a shared queue let a tag run cancel a pending main build).

## Consequences
- + No inbound access to the cluster, no long-lived keys.
- − Secrets must be refreshed every lab session; CD fails with an auth error otherwise.
- − CD changes the image only; manifest changes are applied with `ops/deploy.sh`.
