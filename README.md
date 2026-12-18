# Internship Offers Platform

**CSS4003 DevOps 2 final project** · Dinmukhamed Suleim · prefix `dv-dinmukhamed-suleim-3523`

A small FastAPI service that stores **internship offers** (position, company,
location, description), run like a production service on Google Cloud:
own VPC, GKE, self-hosted MySQL and ClickHouse, Secret Manager, security
gates in CI, Prometheus/Grafana monitoring and Cloud Logging via Fluent Bit,
all built with Terraform.

## Variant

| Field | Value | Where it is applied |
|---|---|---|
| theme | Internship offers | `APP_NAME=internship-offers`, offer fields (`company`, `location`), this README |
| resource_prefix | `dv-dinmukhamed-suleim-3523` | start of every GCP and Kubernetes resource name |
| vpc_cidr | `10.43.0.0/16` | VPC and subnets (`infra/`) |
| db_engine | mysql | self-hosted MySQL 8.4 (`sql/roles.mysql.sql`, StatefulSet) |
| clickhouse_required | yes | ClickHouse receives `events`; dashboard panel reads them |
| cluster | managed-k8s-if-credits | GKE zonal cluster, 2 nodes (GCP $300 trial credits) |
| logging_stack | cloudlogging-fluentbit | Fluent Bit → Google Cloud Logging |
| password_min_length | 15 | MySQL `validate_password.length`, `PASSWORD_MIN_LENGTH`, CI check |
| password_require_symbol | no | `validate_password.special_char_count=0`, `PASSWORD_REQUIRE_SYMBOL=no` |
| hpa_cpu_target | 70 | HorizontalPodAutoscaler `averageUtilization: 70` |
| alert_error_rate_pct | 5 | Prometheus alert: 5xx rate > 5 % |
| alert_p95_ms | 800 | Prometheus alert: p95 latency > 800 ms |
| backup_cron_utc | `14 3 * * *` | backup CronJob schedule |
| backup_retention_days | 30 | lifecycle rule on the backup bucket |

## Offer API

```bash
curl -X POST localhost:8000/api/items -H 'content-type: application/json' \
  -d '{"title":"Junior DevOps intern","company":"Acme","location":"Almaty","description":"3 months, paid"}'
curl localhost:8000/api/items
```

---

*The sections below come from the course template and describe the app itself.*

## What the app does

- Stores **items** (title, description) in a relational database:
  **PostgreSQL** or **MySQL**.
- Stores **attachments** in object storage: a local folder, **Amazon S3** or
  **Google Cloud Storage**.
- Optionally records every write as an event in **ClickHouse** (analytics).
- Exposes **health checks**, **Prometheus metrics** and **JSON logs**.
- Has a **password policy checker** you can use in your security checks.

## Run it locally (5 minutes)

You need Docker with Compose.

```bash
cp .env.example .env            # edit the values; never commit .env
docker compose up --build       # app + PostgreSQL
curl localhost:8000/readyz      # {"ready":true,...}
curl -X POST localhost:8000/api/items -H 'content-type: application/json' -d '{"title":"hello"}'
```

Other local setups:

```bash
# MySQL instead of PostgreSQL: switch DB_URL in .env to the mysql line, then
docker compose --profile mysql up --build
# ClickHouse analytics: uncomment CLICKHOUSE_URL in .env, then
docker compose --profile clickhouse up --build
# Prometheus (:9090) + Grafana (:3000, admin / GRAFANA_ADMIN_PASSWORD) with a ready dashboard
docker compose --profile monitoring up --build
# Port already taken on your machine? APP_PORT=8080 GRAFANA_PORT=3300 docker compose ...
```

Run the tests and the linter without Docker:

```bash
make venv && make test && make lint
```

## Configuration (environment variables)

Every setting is an environment variable. **Any secret can instead be read from
a file**: set `NAME_FILE=/path/to/file` (this is how Kubernetes and Docker
secrets are mounted).

| Variable | Required | Example / default | Meaning |
|---|---|---|---|
| `SECRET_KEY` | **yes** | 48 random chars | App secret. The app refuses to start if it's missing or shorter than 32 characters. |
| `DB_URL` | **yes** | `postgresql+psycopg://app_rw:${DB_PASSWORD}@db:5432/campus` | Database. Use `mysql+pymysql://...` for MySQL. |
| `DB_PASSWORD` | if `DB_URL` has `${DB_PASSWORD}` | from your secret manager | Filled into `DB_URL` and URL-encoded by the app. |
| `CLICKHOUSE_URL` | no | `clickhouse://analytics:PW@clickhouse:8123/campus` | Enables the ClickHouse events table. |
| `STORAGE_BACKEND` | no | `local` · `s3` · `gcs` | Where attachments go. |
| `BUCKET` | for s3/gcs | `ivanov-230103-files` | Bucket name (or a folder for `local`). |
| `APP_NAME` | no | `campus-app` | Shown on the home page. |
| `APP_OWNER` | no | `Ivanov Ivan (230103001)` | **Put your name and ID here.** Shown on `/` and `/info`. |
| `APP_VERSION`, `GIT_SHA` | no | set by your CI | Shown on `/info`; useful to prove which release is running. |
| `LOG_LEVEL`, `LOG_FORMAT` | no | `INFO`, `json` | Logging. Keep JSON in production. |
| `PASSWORD_MIN_LENGTH` | no | `12` | Used by the password checker. |

Cloud credentials are **not** configured here. boto3 (AWS) and
google-cloud-storage (GCP) use their default credential chains: an instance
role or service account in the cloud, `AWS_ENDPOINT_URL` for local emulators.
Never put access keys in the image, the repo or `.env` files you commit.

## Endpoints

| Method & path | What it does |
|---|---|
| `GET /` | HTML page with app name, owner, version and the host that served it |
| `GET /info` | JSON: version, git sha, hostname, db engine, storage backend |
| `GET /healthz` | Liveness: the process is up (no dependencies checked) |
| `GET /readyz` | Readiness: database and storage reachable, else **503** |
| `GET /metrics` | Prometheus: `http_requests_total`, `http_request_duration_seconds`, `items_total`, `db_up` |
| `GET/POST /api/items` | List (with `limit`, `offset`) / create items |
| `GET/PUT/DELETE /api/items/{id}` | Read / update / delete one item |
| `POST/GET /api/items/{id}/attachment` | Upload / download a file (multipart field `file`, max 10 MB) |
| `POST /api/admin/check-password` | `{"password": "..."}` → which policy rules pass |

Interactive API docs: `http://localhost:8000/docs`.

## What's in the repo

```
app/                 the service (FastAPI, SQLAlchemy, prometheus-client)
app/sql/             EXAMPLE least-privilege roles for PostgreSQL / MySQL, ClickHouse DDL
tests/               pytest suite (uses SQLite, no services needed)
Dockerfile           multi-stage, non-root, with HEALTHCHECK
compose.yaml         LOCAL development only
deploy/local/        Prometheus + Grafana config for the local monitoring profile
.github/workflows/   ci.yml: lint + tests only
```

## What is deliberately left for you

The template stops at "runs on my laptop". Your project adds, depending on your
course and variant:

- **Infrastructure as code** (Terraform) for your cloud: AWS **or** GCP.
- **Networking**: your own VPC, subnets and firewall rules; the database is
  never reachable from the internet.
- **Orchestration**: Kubernetes manifests or a Helm chart (Deployment,
  Service, Ingress, probes using `/healthz` and `/readyz`, resource limits,
  autoscaling), or the platform your variant requires.
- **Database**: your own PostgreSQL / MySQL (and ClickHouse if your variant
  has it) with separate roles (`admin`, `app_rw`, `app_ro`), a password policy
  and backups. Start from `app/sql/`, then harden it.
- **Secrets**: a cloud secret manager (AWS Secrets Manager / SSM Parameter
  Store, or GCP Secret Manager), delivered to the app as env vars or files.
- **CI/CD**: extend `ci.yml` with image build, security checks (secret scan,
  image scan, dependency audit, password policy), push to a registry, deploy
  and rollback.
- **Monitoring and logging**: scrape `/metrics`, dashboards, alert rules,
  central collection of the JSON logs.

Keep the app code mostly as it is: you're graded on how you build, ship, secure
and run it, not on new features.

## Database (MySQL, least privilege)

| Role | Grants | Used by |
|---|---|---|
| `admin` | ALL on `internships.*` | schema changes (`sql/schema.mysql.sql`) |
| `app_rw` | SELECT, INSERT, UPDATE, DELETE on `internships.items` | the app |
| `app_ro` | SELECT on `internships.*` | Grafana, reporting |
| `backup` | SELECT, LOCK TABLES, SHOW VIEW, EVENT, TRIGGER, PROCESS | `ops/backup.sh` |
| `exporter` | PROCESS, REPLICATION CLIENT, SELECT | mysqld_exporter |

Password policy in MySQL (`db/init/01-password-policy.sql`): `validate_password.length=15`,
`special_char_count=0` (symbol not required), mixed case and a digit required.

```bash
ops/gen-local-env.sh          # .env with random passwords that pass the policy
docker compose up --build     # app + MySQL + ClickHouse
ops/verify-db-roles.sh        # app_ro cannot INSERT, app_rw cannot DROP, weak password rejected
```

## Operations scripts

| Script | What it does |
|---|---|
| `ops/healthcheck.sh <url>` | checks `/healthz`, `/readyz`, `/info` and latency (≤ 800 ms); exit 1 if unhealthy |
| `ops/backup.sh all <dir> s3://<bucket>/mysql` | `mysqldump` → gzip → checksum → upload to S3 |
| `ops/restore.sh latest s3://<bucket>/mysql --yes` | downloads the newest dump, checks the checksum, loads it |
| `ops/verify-db-roles.sh [compose\|k8s]` | proves least privilege and the password policy |

Backups run as a Kubernetes CronJob at `14 3 * * *` (UTC). The S3 backup bucket
deletes objects older than 30 days with a lifecycle rule.

## Troubleshooting: the app is down

Work from the outside in: URL → Ingress → Service → Pods → DB.

```bash
ops/healthcheck.sh http://<ingress-ip>                  # which check fails?
kubectl -n dv-dinmukhamed-suleim-3523 get pods -o wide   # CrashLoopBackOff? Pending? which node?
kubectl -n dv-dinmukhamed-suleim-3523 describe pod <pod> # events: probes, OOMKilled, image pull
kubectl -n dv-dinmukhamed-suleim-3523 logs <pod> --previous   # logs of the crashed container
kubectl -n dv-dinmukhamed-suleim-3523 get endpoints,svc,ingress   # does the Service have endpoints?
kubectl -n dv-dinmukhamed-suleim-3523 rollout history deploy/dv-dinmukhamed-suleim-3523-app
kubectl -n dv-dinmukhamed-suleim-3523 exec -it mysql-0 -- mysqladmin -uroot -p ping   # DB alive?
kubectl -n dv-dinmukhamed-suleim-3523 run net --rm -it --image=busybox -- \
  sh -c 'nc -zv dv-dinmukhamed-suleim-3523-mysql 3306'   # DB reachable from the cluster?
kubectl top pods -n dv-dinmukhamed-suleim-3523; kubectl get nodes   # CPU/memory, node NotReady?
```

On a VM (or locally): `ss -tlnp | grep 8000` (is it listening?), `curl -v localhost:8000/readyz`,
`journalctl -u <service> -n 100`, `docker compose logs -f app`.

Quick fixes: bad release → `kubectl rollout undo deploy/dv-dinmukhamed-suleim-3523-app`;
DB password rotated → re-sync the Secret and `kubectl rollout restart`; data lost → `ops/restore.sh`.

## CI security gates (every PR, failure blocks the merge)

| Gate | Tool | Fails when |
|---|---|---|
| secret scan | gitleaks (full history) | any secret in any commit |
| image scan | Trivy | a fixable HIGH or CRITICAL vulnerability in the image |
| dependency audit | pip-audit | a known vulnerability in `requirements.txt` |
| IaC scan | `trivy config` | HIGH/CRITICAL misconfiguration in Dockerfile, Terraform, manifests |
| password policy | `ops/check-password-policy.sh` | a weak password is accepted or a strong one rejected |

Accepted exceptions live in `.trivyignore.yaml`, limited to specific files, each with a reason.

## Kubernetes (k3s)

Manifests are in [`k8s/`](k8s/) (Kustomize). Everything is in namespace
`dv-dinmukhamed-suleim-3523`; every object name starts with the prefix.

| Object | Details |
|---|---|
| app Deployment | 2+ replicas spread over both nodes, requests/limits, liveness `/healthz`, readiness `/readyz`, non-root, read-only root FS, `maxUnavailable: 0` |
| HPA | 2–6 replicas, target **70 %** CPU |
| Ingress | Traefik, behind the ALB |
| MySQL, ClickHouse | StatefulSets on the server node, local-path volumes, ClusterIP only |
| NetworkPolicies | default deny; MySQL/ClickHouse only from labelled clients |
| Secrets | External Secrets Operator ← AWS Secrets Manager (node role, no keys) |
| backup CronJob | `14 3 * * *` UTC → S3; restore drill: `k8s/jobs/restore.yaml` |

```bash
ops/k3s-connect.sh &                         # kubectl over SSM
export KUBECONFIG=~/.kube/dv-dinmukhamed-suleim-3523.yaml
ops/install-addons.sh                        # External Secrets Operator (once)
ops/deploy.sh <git-sha|vX.Y.Z>               # apply everything, wait for rollout
ops/verify-db-roles.sh k8s                   # least-privilege proof in the cluster
```

## CI/CD

| Trigger | What happens |
|---|---|
| pull request | `ci.yml`: lint, tests, 5 security gates (must pass to merge) |
| merge to `main` | `cd.yml`: build → push `<ECR>:<git sha>` → roll out (environment `staging`) → smoke test |
| tag `vX.Y.Z` | `cd.yml`: re-tag the same image as `vX.Y.Z` → **manual approval** (environment `production`) → roll out → smoke test → GitHub Release |
| Actions → rollback | `rollback.yml`: `kubectl rollout undo`, or deploy a given tag |

Roll back by hand in one command: `ops/ssm-rollout.sh --undo`.

The cluster API is private, so deploys run `kubectl` on the k3s server through
AWS SSM Run Command (`ops/ssm-rollout.sh`). Learner Lab cannot create an OIDC role, so
CD uses the lab's short-lived session credentials (≈4 h) as repository secrets;
there is no long-lived key in GitHub.

## Monitoring and alerts

`ops/install-monitoring.sh` installs kube-prometheus-stack, the MySQL exporter, a
ServiceMonitor for the app, the alert rules and the Grafana dashboard
(`monitoring/`). Grafana and Prometheus are not exposed to the internet:

```bash
kubectl -n monitoring port-forward svc/dv-dinmukhamed-suleim-3523-mon-grafana 3000:80
```

| Alert | Fires when |
|---|---|
| `HighErrorRate` | 5xx responses > **5 %** of user requests for 2 min |
| `HighLatencyP95` | p95 latency > **800 ms** for 2 min |
| `AppPodsRestarting` | more than 3 restarts in 15 min |
| `AppDatabaseDown` | MySQL does not answer |
| `BackupFailed` | the backup CronJob failed |

Dashboard: requests/s, error %, p95 (with the alert lines), replicas and restarts,
node CPU and memory, MySQL, and offer events per hour from ClickHouse.

## Logging

Fluent Bit runs as a DaemonSet (`ops/install-logging.sh`, values in `logging/`) and ships
container logs to CloudWatch Logs, group `/dv-dinmukhamed-suleim-3523/k8s`, one stream per pod.
The app writes one JSON line per request with a `request_id`, so one request can be
followed across pods:

```bash
curl -H 'x-request-id: demo-123' "$URL/api/items"
ops/find-request.sh demo-123
```
