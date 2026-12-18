#!/usr/bin/env bash
# MySQL backup -> gzip -> object storage (Amazon S3; gs:// also works).
#
# Usage:
#   ops/backup.sh dump   <out-dir>                 mysqldump into <out-dir>/<db>-<UTC time>.sql.gz
#   ops/backup.sh upload <file|dir> <s3://bucket/prefix>   copy dump(s) to the bucket
#   ops/backup.sh all    <out-dir> <s3://bucket/prefix>    dump, then upload
#
# Environment:
#   MYSQL_HOST (default mysql), MYSQL_PORT (3306), MYSQL_DATABASE (internships)
#   MYSQL_USER (backup), MYSQL_PASSWORD or MYSQL_PASSWORD_FILE
#
# In Kubernetes the CronJob (schedule "14 3 * * *" UTC, the variant) runs
# "dump" in a mysql image and "upload" in an aws-cli image (node IAM role).
# Old backups are deleted by the bucket lifecycle rule (30 days), not here.
set -Eeuo pipefail

usage() { sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//' >&2; }
log() { printf '%s backup: %s\n' "$(date -u +%FT%TZ)" "$*" >&2; }
die() { log "ERROR: $*"; exit 1; }

password() {
  if [[ -n "${MYSQL_PASSWORD_FILE:-}" ]]; then tr -d '\r\n' <"$MYSQL_PASSWORD_FILE"
  elif [[ -n "${MYSQL_PASSWORD:-}" ]]; then printf '%s' "$MYSQL_PASSWORD"
  else die "set MYSQL_PASSWORD or MYSQL_PASSWORD_FILE"; fi
}

dump() {
  local out_dir="$1" db="${MYSQL_DATABASE:-internships}" file
  command -v mysqldump >/dev/null || die "mysqldump not found"
  mkdir -p "$out_dir"
  file="$out_dir/${db}-$(date -u +%Y%m%dT%H%M%SZ).sql.gz"
  # never leave a partial dump behind: a failed attempt must not be uploaded later
  trap 'rm -f "$file" "$file.sha256"' ERR
  log "dumping $db from ${MYSQL_HOST:-mysql}:${MYSQL_PORT:-3306} to $file"
  MYSQL_PWD="$(password)" mysqldump \
    -h "${MYSQL_HOST:-mysql}" -P "${MYSQL_PORT:-3306}" -u "${MYSQL_USER:-backup}" \
    --single-transaction --quick --routines --triggers --events \
    --no-tablespaces --set-gtid-purged=OFF --databases "$db" | gzip -9 >"$file"
  gzip -t "$file" || die "dump is not a valid gzip file"
  zcat "$file" | grep -q "CREATE TABLE" || die "dump has no tables"
  (cd "$out_dir" && sha256sum "$(basename "$file")" >"$(basename "$file").sha256")
  trap - ERR
  log "ok: $(du -h "$file" | cut -f1) $file"
  echo "$file"
}

copy_to() { # file, destination prefix
  case "$2" in
    s3://*) command -v aws >/dev/null || die "aws CLI not found"
            aws s3 cp --only-show-errors "$1" "$2/$(basename "$1")" ;;
    gs://*) command -v gcloud >/dev/null || die "gcloud not found"
            gcloud storage cp "$1" "$2/" ;;
    *) die "destination must be s3://bucket/prefix or gs://bucket/prefix" ;;
  esac
}

upload() {
  local src="$1" dest="${2%/}" f
  local files=()
  if [[ -d "$src" ]]; then
    shopt -s nullglob
    files=("$src"/*.sql.gz "$src"/*.sha256)
    ((${#files[@]})) || die "no dumps in $src"
  else
    [[ -f "$src" ]] || die "no such file: $src"
    files=("$src" "$src.sha256")
  fi
  for f in "${files[@]}"; do copy_to "$f" "$dest"; done
  log "uploaded ${#files[@]} file(s) to $dest/"
}

case "${1:-}" in
  dump)   [[ $# -eq 2 ]] || { usage; exit 2; }; dump "$2" >/dev/null ;;
  upload) [[ $# -eq 3 ]] || { usage; exit 2; }; upload "$2" "$3" ;;
  all)    [[ $# -eq 3 ]] || { usage; exit 2; }; f="$(dump "$2")"; upload "$f" "$3" ;;
  -h|--help) usage; exit 0 ;;
  *) usage; exit 2 ;;
esac
