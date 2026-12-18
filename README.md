# Internship Offers Platform

**CSS4003 DevOps 2 final project** · Dinmukhamed Suleim · prefix `dv-dinmukhamed-suleim-3523`

A small FastAPI service that stores **internship offers** (position, company, location,
description), run like a production service on **AWS** (Academy Learner Lab): Terraform,
a private 2-node k3s cluster, self-hosted MySQL and ClickHouse, Secrets Manager with
External Secrets, security gates in CI, CD with approval, Prometheus/Grafana alerts and
CloudWatch Logs through Fluent Bit.

| | |
|---|---|
| App URL | `terraform -chdir=infra output -raw app_url` (ALB, HTTP) |
| Demo video | **[VIDEO LINK]** |
| Grafana | `kubectl -n monitoring port-forward svc/dv-dinmukhamed-suleim-3523-mon-grafana 3000:80` → http://localhost:3000 |
| Prometheus / alerts | `kubectl -n monitoring port-forward svc/dv-dinmukhamed-suleim-3523-prometheus 9090:9090` → http://localhost:9090/alerts |
| Dashboard JSON | [`monitoring/dashboard.json`](monitoring/dashboard.json) |
| Decisions | [`docs/adr/`](docs/adr/) · Drills: [`docs/DRILLS.md`](docs/DRILLS.md) · Cost: [`docs/COST.md`](docs/COST.md) |

## Variant

| Field | Value | Where it is applied |
|---|---|---|
| theme | Internship offers | `APP_NAME=internship-offers`, offer fields `company`, `location` |
| resource_prefix | `dv-dinmukhamed-suleim-3523` | every AWS and Kubernetes name (ALB/TG: `dv-suleim-3523-*`, AWS 32-char limit) |
| vpc_cidr | `10.43.0.0/16` | `infra/network.tf`: public `10.43.0.0/24`, `10.43.1.0/24`; private `10.43.16.0/20`, `10.43.32.0/20` |
| db_engine | mysql | MySQL 8.4 StatefulSet, `sql/roles.mysql.sql` |
| clickhouse_required | yes | ClickHouse StatefulSet, `internships.events`, Grafana panel |
| cluster | managed-k8s-if-credits | **fallback k3s-2-nodes**: no GCP credits, no EKS in Learner Lab ([ADR 0001](docs/adr/0001-k3s-on-aws-learner-lab.md)) |
| logging_stack | cloud-logging-fluentbit | Fluent Bit DaemonSet → CloudWatch Logs `/dv-dinmukhamed-suleim-3523/k8s` |
| password min length | 15 | MySQL `validate_password.length=15`, `PASSWORD_MIN_LENGTH`, CI gate |
| password symbol required | no | `validate_password.special_char_count=0`, `PASSWORD_REQUIRE_SYMBOL=no` |
| HPA CPU target | 70 % | `k8s/app/hpa.yaml` |
| alert error rate | > 5 % | `HighErrorRate` in `monitoring/monitoring.yaml` |
| alert p95 latency | > 800 ms | `HighLatencyP95` (histogram has a 0.8 s bucket) |
| backup schedule | `14 3 * * *` UTC | `k8s/backup/cronjob.yaml` |
| backup retention | 30 days | S3 lifecycle rule in `infra/storage.tf` |

## Architecture

```mermaid
flowchart LR
  user([User]) -->|HTTP :80| alb[ALB<br/>public subnets a, b]
  subgraph vpc[VPC 10.43.0.0/16]
    alb -->|:80 only from ALB SG| t1 & t2
    subgraph srv[k3s server · private-a]
      t1[Traefik] --> a1[app pod]
      mysql[(MySQL 8.4)]
      ch[(ClickHouse)]
      mon[Prometheus · Grafana]
    end
    subgraph agt[k3s agent · private-b]
      t2[Traefik] --> a2[app pod]
    end
    a1 & a2 --> mysql
    a1 & a2 --> ch
    nat[NAT gateway]
  end
  srv & agt -->|outbound only| nat --> aws[(ECR · S3 · Secrets Manager · CloudWatch)]
  gh[GitHub Actions] -->|push image| ecr[(ECR)]
  gh -->|SSM Run Command| srv
  you([Admin laptop]) -->|SSM port forward, no SSH| srv
```

- Only the ALB is reachable from the internet. Nodes have no public IP and no SSH port;
  admin access is AWS SSM. MySQL/ClickHouse are ClusterIP services behind NetworkPolicies.
- App: 2–6 replicas (HPA 70 %), one per node, PDB, probes `/healthz` and `/readyz`,
  non-root, read-only root FS. Traefik runs 2 replicas, one per node.
- Secrets: AWS Secrets Manager → External Secrets Operator → Kubernetes Secrets (node role, no keys).

## Deploy from zero

```bash
# 0. Learner Lab: Start Lab -> AWS Details -> AWS CLI -> paste into ~/.aws/credentials
aws sts get-caller-identity

# 1. Infrastructure (~5 min + ~5 min of node bootstrap)
infra/bootstrap/create-state-bucket.sh
terraform -chdir=infra init && terraform -chdir=infra apply
ops/seed-secrets.sh                                 # random secret values

# 2. Cluster access (keep running in a second terminal)
ops/k3s-connect.sh
export KUBECONFIG=~/.kube/dv-dinmukhamed-suleim-3523.yaml

# 3. Platform add-ons
ops/install-addons.sh       # Traefik HA, External Secrets
ops/install-monitoring.sh   # Prometheus, Grafana, alerts, MySQL exporter
ops/install-logging.sh      # Fluent Bit -> CloudWatch

# 4. App: first image, then CD takes over
REPO=$(terraform -chdir=infra output -raw ecr_repository)
aws ecr get-login-password | docker login -u AWS --password-stdin "${REPO%%/*}"
docker buildx build --platform linux/amd64 -t "$REPO:$(git rev-parse --short=12 HEAD)" --push .
ECR_REPOSITORY=$REPO ops/deploy.sh "$(git rev-parse --short=12 HEAD)"
ops/healthcheck.sh -t 2000 "$(terraform -chdir=infra output -raw app_url)"
```

For CD, set repository secrets `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`,
`AWS_SESSION_TOKEN` (Learner Lab session, ~4 h), variable `APP_URL`, and
environments `staging` and `production` (required reviewer).

## Release and roll back

| What | How |
|---|---|
| Deploy | merge a PR → `cd.yml` builds `<ECR>:<git sha>` and rolls it out |
| Release | `git tag -a vX.Y.Z <sha> && git push origin vX.Y.Z` → same image re-tagged → approval → production → GitHub Release |
| **Roll back** | `ops/ssm-rollout.sh --undo` · or Actions → **rollback** → Run workflow · or `ops/ssm-rollout.sh <older tag>` |

Images are tagged with the git SHA and semver, never `latest` (ECR tags are immutable).

## CI security gates (every PR, failure blocks the merge)

| Gate | Tool | Fails when |
|---|---|---|
| lint and tests | ruff, pytest, shellcheck | any failure |
| secret scan | gitleaks (full history) | a secret in any commit |
| dependency audit | pip-audit | a known vulnerability in `requirements.txt` |
| IaC scan | `trivy config` | HIGH/CRITICAL misconfiguration (exceptions: `.trivyignore.yaml`, with reasons) |
| image scan | `trivy image` | fixable HIGH/CRITICAL CVE |
| password policy | `ops/check-password-policy.sh` | weak password accepted / strong rejected |

`main` is protected (ruleset `protect-main`): PR required, all six checks must pass,
no force-push, no deletion.

## Database (MySQL, least privilege)

| Role | Grants | Used by |
|---|---|---|
| `admin` | ALL on `internships.*` | schema, restore |
| `app_rw` | SELECT, INSERT, UPDATE, DELETE on `internships.items` | the app |
| `app_ro` | SELECT on `internships.*` | reporting |
| `backup` | SELECT, LOCK TABLES, SHOW VIEW, EVENT, TRIGGER, PROCESS | backup CronJob |
| `exporter` | PROCESS, REPLICATION CLIENT, SELECT | mysqld_exporter |

Proof: `ops/verify-db-roles.sh k8s` (app_ro cannot INSERT, app_rw cannot DROP TABLE,
a 10-character password is rejected).

## Operations

| Script | Purpose |
|---|---|
| `ops/healthcheck.sh [-t ms] <url>` | `/healthz`, `/readyz`, `/info` with retries and a latency limit |
| `ops/backup.sh`, `ops/restore.sh` | mysqldump → gzip → sha256 → S3, and back (used by the CronJob / restore Job) |
| `ops/rotate-db-password.sh <url>` | zero-downtime rotation of the app's DB password |
| `ops/load-test.sh start|stop` | in-cluster load for the HPA |
| `ops/find-request.sh <request_id>` | follow one request in CloudWatch Logs |
| `ops/ssm-rollout.sh <tag>|--undo` | roll out / roll back through SSM |

Drills and their results: [`docs/DRILLS.md`](docs/DRILLS.md).

## Troubleshooting: the app is down

Work from the outside in: URL → Ingress → Service → Pods → DB.

```bash
ops/healthcheck.sh -t 2000 <app_url>                    # which check fails?
kubectl -n dv-dinmukhamed-suleim-3523 get pods -o wide   # CrashLoopBackOff? Pending? which node?
kubectl -n dv-dinmukhamed-suleim-3523 describe pod <pod> # events: probes, OOMKilled, image pull
kubectl -n dv-dinmukhamed-suleim-3523 logs <pod> --previous   # logs of the crashed container
kubectl -n dv-dinmukhamed-suleim-3523 get endpoints,svc,ingress   # does the Service have endpoints?
kubectl -n dv-dinmukhamed-suleim-3523 rollout history deploy/dv-dinmukhamed-suleim-3523-app
kubectl -n dv-dinmukhamed-suleim-3523 exec -it dv-dinmukhamed-suleim-3523-mysql-0 -- mysqladmin -uroot -p ping   # DB alive?
kubectl -n dv-dinmukhamed-suleim-3523 run net --rm -it --image=busybox -- \
  sh -c 'nc -zv dv-dinmukhamed-suleim-3523-mysql 3306'   # DB reachable from the cluster?
kubectl top pods -n dv-dinmukhamed-suleim-3523; kubectl get nodes   # CPU/memory, node NotReady?
```

On a VM (or locally): `ss -tlnp | grep 8000` (is it listening?), `curl -v localhost:8000/readyz`,
`journalctl -u <service> -n 100`, `docker compose logs -f app`.

Quick fixes: bad release → `kubectl rollout undo deploy/dv-dinmukhamed-suleim-3523-app`;
DB password rotated → re-sync the Secret and `kubectl rollout restart`; data lost → `ops/restore.sh`.

Node or Learner Lab session problems: `aws ec2 describe-instances --filters Name=tag:project,Values=dv-dinmukhamed-suleim-3523 --query 'Reservations[].Instances[].[Tags[?Key==`Name`]|[0].Value,State.Name]'`;
start stopped nodes with `aws ec2 start-instances`; refresh `~/.aws/credentials` and the
three GitHub secrets after each new lab session.

## Repository map

`app/` FastAPI service ([docs/APP.md](docs/APP.md)) · `infra/` Terraform · `k8s/` manifests ·
`monitoring/` Prometheus/Grafana · `logging/` Fluent Bit · `ops/` scripts · `sql/`, `db/` MySQL ·
`.github/workflows/` CI, CD, rollback · `docs/` ADRs, drills, cost.
