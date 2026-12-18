# Changelog

All notable changes to this project are documented here.
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and the project uses [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Fixed
- Terraform: a new Ubuntu AMI no longer makes `plan` replace both k3s nodes (`ignore_changes = [ami]`).

## [1.0.0] - 2026-12-19

### Added
- Project README: architecture diagram, deploy from zero, release and rollback, gates, troubleshooting.
- ADRs 0001-0006 (k3s on Learner Lab, logging, secrets, backups, CD through SSM, ingress HA).
- Cost estimate and destruction record (`docs/COST.md`); Grafana dashboard JSON (`monitoring/dashboard.json`).

### Changed
- App pods sleep 10 s in `preStop`, so rollouts do not hit terminating pods (no 502).

### Fixed
- Node failure drill: the single Traefik replica was a single point of failure. Traefik now runs 2 replicas on different nodes with a PDB; app and Traefik leave an unreachable node after 30 s.
- App replicas must spread over both nodes (`DoNotSchedule`, taints honored); before, both could land on one node.
- Docs: Prometheus service name (the chart trims its base name).
- Backups: a failed dump attempt no longer leaves a partial file that gets uploaded.

## [0.2.0] - 2026-12-18

### Added
- Monitoring: kube-prometheus-stack, MySQL exporter, Grafana dashboard (RED, nodes, MySQL, ClickHouse).
- Alerts: 5xx rate > 5 %, p95 latency > 800 ms, restarts, DB down, backup failed.
- Logging: Fluent Bit DaemonSet to CloudWatch Logs; `ops/find-request.sh` follows a request_id.
- Drill scripts: `ops/load-test.sh` (HPA), `ops/rotate-db-password.sh`; `docs/DRILLS.md`.

### Changed
- Latency histogram has a 0.8 s bucket, so the p95 alert threshold is exact.

## [0.1.0] - 2026-12-18

### Added
- Terraform for AWS Learner Lab: VPC 10.43.0.0/16, private k3s nodes, ALB, ECR, S3, Secrets Manager.
- Kubernetes: app (2+ replicas, probes, HPA 70 %), MySQL and ClickHouse StatefulSets,
  NetworkPolicies, External Secrets, backup CronJob `14 3 * * *` UTC, restore Job.
- CD: build -> ECR -> rollout through SSM on merge; tags promote the same image with approval.
- CI security gates: gitleaks, Trivy image and config, pip-audit, password policy check.
- MySQL least-privilege roles and `validate_password` (length 15, no symbol required).
- Ops scripts: backup, restore, healthcheck, deploy, ssm-rollout.

### Fixed
- Pods run as non-root with dropped capabilities (Trivy KSV-0118, KSV-0014).
- Learner Lab S3 policy: buckets created by the AWS CLI, configured by Terraform.

## [0.0.1] - 2026-12-15

### Added
- Internship offers theme: `APP_NAME=internship-offers`, offer fields `company` and `location`.
- Variant table in the README.
- Password policy from the variant: minimum length 15, symbol not required (`PASSWORD_REQUIRE_SYMBOL`).
