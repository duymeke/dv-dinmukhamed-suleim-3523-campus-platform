#!/usr/bin/env bash
# Creates .env for LOCAL development with fresh random passwords that pass the
# variant policy (15+ chars, upper, lower, digit; no symbol needed).
# Usage: ops/gen-local-env.sh [--force]
set -euo pipefail

usage() { echo "Usage: $0 [--force]   (writes .env from .env.example)" >&2; }
[[ "${1:-}" == "-h" || "${1:-}" == "--help" ]] && { usage; exit 0; }

cd "$(dirname "$0")/.."
if [[ -e .env && "${1:-}" != "--force" ]]; then
  echo ".env already exists; use --force to overwrite" >&2
  exit 1
fi

pw() { # 24 random letters/digits, always with upper, lower and digit
  local p
  while :; do
    p="$(LC_ALL=C tr -dc 'A-Za-z0-9' </dev/urandom | head -c 24)"
    [[ "$p" =~ [A-Z] && "$p" =~ [a-z] && "$p" =~ [0-9] ]] && { echo "$p"; return; }
  done
}

ch="$(pw)"
sed -e "s|^SECRET_KEY=.*|SECRET_KEY=$(LC_ALL=C tr -dc 'A-Za-z0-9' </dev/urandom | head -c 48)|" \
    -e "s|^DB_PASSWORD=.*|DB_PASSWORD=$(pw)|" \
    -e "s|^MYSQL_ROOT_PASSWORD=.*|MYSQL_ROOT_PASSWORD=$(pw)|" \
    -e "s|^MYSQL_ADMIN_PASSWORD=.*|MYSQL_ADMIN_PASSWORD=$(pw)|" \
    -e "s|^MYSQL_APP_RO_PASSWORD=.*|MYSQL_APP_RO_PASSWORD=$(pw)|" \
    -e "s|^MYSQL_BACKUP_PASSWORD=.*|MYSQL_BACKUP_PASSWORD=$(pw)|" \
    -e "s|^MYSQL_EXPORTER_PASSWORD=.*|MYSQL_EXPORTER_PASSWORD=$(pw)|" \
    -e "s|^CLICKHOUSE_PASSWORD=.*|CLICKHOUSE_PASSWORD=$ch|" \
    -e "s|^CLICKHOUSE_URL=.*|CLICKHOUSE_URL=clickhouse://analytics:$ch@clickhouse:8123/internships|" \
    -e "s|^GRAFANA_ADMIN_PASSWORD=.*|GRAFANA_ADMIN_PASSWORD=$(pw)|" \
    .env.example > .env
chmod 600 .env
echo "wrote .env (not committed: it is in .gitignore)"
