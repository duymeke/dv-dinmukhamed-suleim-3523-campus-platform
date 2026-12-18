#!/usr/bin/env bash
# Installs Fluent Bit (DaemonSet) shipping container logs to CloudWatch Logs.
# Usage: ops/install-logging.sh
# Find one request across pods by its request_id (CloudWatch Logs Insights):
#   ops/find-request.sh <request_id>
set -euo pipefail

usage() { sed -n '2,5p' "$0" | sed 's/^# \{0,1\}//' >&2; }
[[ "${1:-}" == "-h" || "${1:-}" == "--help" ]] && { usage; exit 0; }
for t in kubectl helm; do command -v "$t" >/dev/null || { echo "$t not found" >&2; exit 1; }; done
cd "$(dirname "$0")/.."

kubectl create namespace logging --dry-run=client -o yaml | kubectl apply -f -
helm repo add fluent https://fluent.github.io/helm-charts >/dev/null
helm repo update >/dev/null
helm upgrade --install dv-dinmukhamed-suleim-3523-logging fluent/fluent-bit \
  --namespace logging -f logging/fluent-bit-values.yaml --wait --timeout 5m
kubectl -n logging get pods -o wide
