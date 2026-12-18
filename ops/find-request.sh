#!/usr/bin/env bash
# Follows one request through the logs in CloudWatch by its request_id.
# The app logs every request as JSON with request_id; send your own id with
#   curl -H 'x-request-id: demo-123' "$URL/api/items"
#
# Usage: ops/find-request.sh <request_id> [minutes back, default 60]
set -euo pipefail

usage() { sed -n '2,7p' "$0" | sed 's/^# \{0,1\}//' >&2; }
[[ $# -ge 1 && "$1" != -h && "$1" != --help ]] || { usage; exit 2; }
id="$1"; minutes="${2:-60}"
[[ "$id" =~ ^[A-Za-z0-9_-]+$ ]] || { echo "request_id may only use letters, digits, _ and -" >&2; exit 2; }
export AWS_REGION="${AWS_REGION:-us-east-1}"

now="$(date +%s)"
query="fields @timestamp, kubernetes.pod_name, method, path, status, duration_ms, message
| filter request_id = '$id'
| sort @timestamp asc"
qid="$(aws logs start-query --log-group-name /dv-dinmukhamed-suleim-3523/k8s \
  --start-time $((now - minutes * 60)) --end-time "$now" --query-string "$query" \
  --query queryId --output text)"

for _ in $(seq 1 30); do
  status="$(aws logs get-query-results --query-id "$qid" --query status --output text)"
  [[ "$status" == Complete || "$status" == Failed ]] && break
  sleep 2
done
aws logs get-query-results --query-id "$qid" --output table --query 'results[*][*].[field,value]'
