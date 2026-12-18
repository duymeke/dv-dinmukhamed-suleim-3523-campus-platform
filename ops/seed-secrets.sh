#!/usr/bin/env bash
# Puts random values into the AWS Secrets Manager secrets created by Terraform.
# Values are generated here and go straight to Secrets Manager: they are never
# printed, never written to disk and never part of the Terraform state.
#
# Usage: ops/seed-secrets.sh [--rotate <name>]
#   no argument       fill every secret that has no value yet
#   --rotate <name>   put a NEW value into one secret, e.g. --rotate mysql-app-rw-password
# Needs: aws CLI with Learner Lab credentials (region from AWS_REGION, default us-east-1).
set -euo pipefail

PREFIX="dv-dinmukhamed-suleim-3523"
export AWS_REGION="${AWS_REGION:-us-east-1}"
NAMES=(mysql-root-password mysql-admin-password mysql-app-rw-password mysql-app-ro-password
  mysql-backup-password mysql-exporter-password clickhouse-password clickhouse-reader-password
  app-secret-key grafana-admin-password)

usage() { sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//' >&2; }

gen() { # $1 = length; letters+digits, always upper, lower and digit (variant policy)
  local p
  while :; do
    p="$(LC_ALL=C tr -dc 'A-Za-z0-9' </dev/urandom | head -c "$1")"
    [[ "$p" =~ [A-Z] && "$p" =~ [a-z] && "$p" =~ [0-9] ]] && { printf '%s' "$p"; return; }
  done
}

put_value() { # $1 = short name
  local len=24
  [[ "$1" == app-secret-key ]] && len=48
  aws secretsmanager put-secret-value --secret-id "$PREFIX/$1" \
    --secret-string "$(gen "$len")" >/dev/null
  echo "new value: $PREFIX/$1"
}

has_value() {
  [[ "$(aws secretsmanager list-secret-version-ids --secret-id "$PREFIX/$1" \
    --query 'length(Versions)' --output text)" != "0" ]]
}

command -v aws >/dev/null || { echo "aws CLI not found" >&2; exit 1; }

case "${1:-}" in
  "")
    for n in "${NAMES[@]}"; do
      if has_value "$n"; then echo "already set: $PREFIX/$n"; else put_value "$n"; fi
    done ;;
  --rotate)
    [[ $# -eq 2 ]] || { usage; exit 2; }
    printf '%s\n' "${NAMES[@]}" | grep -qx "$2" || { echo "unknown secret: $2" >&2; exit 2; }
    put_value "$2" ;;
  -h|--help) usage ;;
  *) usage; exit 2 ;;
esac
