#!/usr/bin/env bash
# Runs once, on first start of an empty MySQL data dir (docker-entrypoint-initdb.d).
# Fills the role passwords into sql/roles.mysql.sql and applies it as root.
# Each password comes from NAME or from NAME_FILE (a mounted secret).
set -euo pipefail

read_secret() {
  local name="$1" file_var="${1}_FILE"
  if [[ -n "${!file_var:-}" ]]; then
    tr -d '\r\n' < "${!file_var}"
  elif [[ -n "${!name:-}" ]]; then
    printf '%s' "${!name}"
  else
    echo "03-roles.sh: $name or ${name}_FILE must be set" >&2
    exit 1
  fi
}

sql="$(cat /roles.mysql.sql)"
for name in ADMIN APP_RW APP_RO BACKUP EXPORTER; do
  value="$(read_secret "MYSQL_${name}_PASSWORD")"
  if [[ ! "$value" =~ ^[A-Za-z0-9_.~-]+$ ]]; then
    echo "03-roles.sh: MYSQL_${name}_PASSWORD may only use letters, digits and _ . ~ -" >&2
    exit 1
  fi
  sql="${sql//__${name}_PASSWORD__/$value}"
done

if declare -F docker_process_sql >/dev/null; then
  docker_process_sql <<<"$sql"
else
  mysql -uroot -p"$(read_secret MYSQL_ROOT_PASSWORD)" <<<"$sql"
fi
echo "03-roles.sh: users admin, app_rw, app_ro, backup, exporter created"
