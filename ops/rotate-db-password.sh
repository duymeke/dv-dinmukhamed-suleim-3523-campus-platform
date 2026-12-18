#!/usr/bin/env bash
# Rotates the app's MySQL password (app_rw) with no downtime:
#   1. new random value -> AWS Secrets Manager (ops/seed-secrets.sh --rotate)
#   2. ALTER USER app_rw in MySQL to the same value (as root: only root manages users)
#   3. External Secrets re-syncs the Kubernetes Secret now (force-sync annotation)
#   4. rolling restart of the app (maxUnavailable 0) -> pods read the new password
#   5. check: /readyz through the ALB, and the OLD password no longer works
#
# Usage: ops/rotate-db-password.sh <app-url>
# Needs: aws CLI (Learner Lab session), kubectl connected (ops/k3s-connect.sh).
set -euo pipefail

usage() { sed -n '2,11p' "$0" | sed 's/^# \{0,1\}//' >&2; }
[[ $# -eq 1 && "$1" != -h && "$1" != --help ]] || { usage; exit 2; }
URL="${1%/}"
P=dv-dinmukhamed-suleim-3523
NS="$P"
export AWS_REGION="${AWS_REGION:-us-east-1}"
cd "$(dirname "$0")/.."

secret_val() { kubectl -n "$NS" get secret "$1" -o "jsonpath={.data.$2}" | base64 -d; }
old_pw="$(secret_val "$P-app" DB_PASSWORD)"

echo "1/5 new value in Secrets Manager"
ops/seed-secrets.sh --rotate mysql-app-rw-password
new_pw="$(aws secretsmanager get-secret-value --secret-id "$P/mysql-app-rw-password" \
  --query SecretString --output text)"
[[ "$new_pw" != "$old_pw" ]] || { echo "value did not change" >&2; exit 1; }

echo "2/5 ALTER USER app_rw in MySQL"
root_pw="$(secret_val "$P-mysql" root-password)"
kubectl -n "$NS" exec -i "$P-mysql-0" -c mysql -- env MYSQL_PWD="$root_pw" \
  mysql -uroot -h127.0.0.1 -e "ALTER USER 'app_rw'@'%' IDENTIFIED BY '$new_pw';"

echo "3/5 force External Secrets to sync now"
for es in "$P-app" "$P-mysql"; do
  kubectl -n "$NS" annotate externalsecret "$es" force-sync="$(date +%s)" --overwrite >/dev/null
done
for _ in $(seq 1 30); do
  [[ "$(secret_val "$P-app" DB_PASSWORD)" == "$new_pw" ]] && break
  sleep 2
done
[[ "$(secret_val "$P-app" DB_PASSWORD)" == "$new_pw" ]] || { echo "Secret not synced" >&2; exit 1; }

echo "4/5 rolling restart of the app"
kubectl -n "$NS" rollout restart deploy/"$P-app"
kubectl -n "$NS" rollout status deploy/"$P-app" --timeout=300s

echo "5/5 checks"
ops/healthcheck.sh -t 2000 "$URL"
if kubectl -n "$NS" exec -i "$P-mysql-0" -c mysql -- env MYSQL_PWD="$old_pw" \
  mysql -uapp_rw -h127.0.0.1 -e "SELECT 1" >/dev/null 2>&1; then
  echo "FAIL  the old password still works" >&2; exit 1
fi
echo "PASS  old password rejected, app healthy with the new one"
