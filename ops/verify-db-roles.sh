#!/usr/bin/env bash
# Proves least privilege on MySQL:
#   app_ro can SELECT but cannot INSERT
#   app_rw can INSERT but cannot DROP TABLE
#   the server rejects a password shorter than 15 characters
# Usage: ops/verify-db-roles.sh [compose|k8s]
#   compose (default): runs mysql inside the local compose "mysql" container
#   k8s:               runs mysql inside the MySQL pod (namespace from $NAMESPACE)
# Passwords are read from .env (compose) or from the Kubernetes Secret (k8s).
set -euo pipefail

usage() { echo "Usage: $0 [compose|k8s]" >&2; }
mode="${1:-compose}"
case "$mode" in
  -h|--help) usage; exit 0 ;;
  compose|k8s) ;;
  *) usage; exit 2 ;;
esac

DB=internships
if [[ "$mode" == compose ]]; then
  cd "$(dirname "$0")/.."
  set -a
  # shellcheck disable=SC1091
  source .env
  set +a
  RW_PW="$DB_PASSWORD"; RO_PW="$MYSQL_APP_RO_PASSWORD"; ADMIN_PW="$MYSQL_ADMIN_PASSWORD"
  run() { docker compose exec -T -e MYSQL_PWD="$2" mysql mysql -h127.0.0.1 -u"$1" "$DB" -e "$3"; }
else
  NS="${NAMESPACE:-dv-dinmukhamed-suleim-3523}"
  secret() { kubectl -n "$NS" get secret dv-dinmukhamed-suleim-3523-mysql -o "jsonpath={.data.$1}" | base64 -d; }
  RW_PW="$(secret app-rw-password)"; RO_PW="$(secret app-ro-password)"; ADMIN_PW="$(secret admin-password)"
  run() { kubectl -n "$NS" exec -i dv-dinmukhamed-suleim-3523-mysql-0 -c mysql -- env MYSQL_PWD="$2" mysql -h127.0.0.1 -u"$1" "$DB" -e "$3"; }
fi

fail=0
expect_ok()   { if run "$1" "$2" "$3" >/dev/null 2>&1; then echo "PASS  $4"; else echo "FAIL  $4"; fail=1; fi; }
expect_deny() {
  local out
  if out="$(run "$1" "$2" "$3" 2>&1)"; then echo "FAIL  $4 (it was allowed)"; fail=1
  else echo "PASS  $4 -> $(grep -o 'ERROR [0-9]*[^:]*' <<<"$out" | head -1)"; fi
}

expect_ok   app_ro "$RO_PW" "SELECT COUNT(*) FROM items"                    "app_ro can SELECT"
expect_deny app_ro "$RO_PW" "INSERT INTO items(title,description,created_at) VALUES ('x','',NOW())" "app_ro cannot INSERT"
expect_ok   app_rw "$RW_PW" "INSERT INTO items(title,description,created_at) VALUES ('role check','',NOW()); DELETE FROM items WHERE title='role check'" "app_rw can INSERT/DELETE rows"
expect_deny app_rw "$RW_PW" "DROP TABLE items"                               "app_rw cannot DROP TABLE"
expect_deny admin  "$ADMIN_PW" "SET PASSWORD = 'Short1pass'"   "policy rejects a 10-char password"
expect_ok   admin  "$ADMIN_PW" "SELECT 1"                                     "admin can log in"

exit "$fail"
