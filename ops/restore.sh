#!/usr/bin/env bash
# Restore MySQL from a backup made by ops/backup.sh.
#
# Usage:
#   ops/restore.sh fetch <s3://bucket/prefix> <out-dir>   download the LATEST dump, print its path
#   ops/restore.sh load  <file.sql.gz> --yes              load a dump into MySQL (replaces data)
#   ops/restore.sh latest <s3://bucket/prefix> --yes      fetch + load
#
# Environment: MYSQL_HOST (mysql), MYSQL_PORT (3306), MYSQL_USER (admin),
#              MYSQL_PASSWORD or MYSQL_PASSWORD_FILE
# "--yes" is required for anything that writes to the database.
set -euo pipefail

usage() { sed -n '2,11p' "$0" | sed 's/^# \{0,1\}//' >&2; }
log() { printf '%s restore: %s\n' "$(date -u +%FT%TZ)" "$*" >&2; }
die() { log "ERROR: $*"; exit 1; }

password() {
  if [[ -n "${MYSQL_PASSWORD_FILE:-}" ]]; then tr -d '\r\n' <"$MYSQL_PASSWORD_FILE"
  elif [[ -n "${MYSQL_PASSWORD:-}" ]]; then printf '%s' "$MYSQL_PASSWORD"
  else die "set MYSQL_PASSWORD or MYSQL_PASSWORD_FILE"; fi
}

fetch() {
  local src="${1%/}" out_dir="$2" latest
  mkdir -p "$out_dir"
  # names contain a UTC timestamp, so the last one in sort order is the newest
  case "$src" in
    s3://*)
      command -v aws >/dev/null || die "aws CLI not found"
      latest="$(aws s3 ls "$src/" | awk '{print $4}' | grep '\.sql\.gz$' | sort | tail -1)"
      [[ -n "$latest" ]] || die "no backups under $src"
      latest="$src/$latest"
      aws s3 cp --only-show-errors "$latest" "$out_dir/" >&2
      aws s3 cp --only-show-errors "$latest.sha256" "$out_dir/" >&2 ;;
    gs://*)
      command -v gcloud >/dev/null || die "gcloud not found"
      latest="$(gcloud storage ls "$src/*.sql.gz" | sort | tail -1)"
      [[ -n "$latest" ]] || die "no backups under $src"
      gcloud storage cp "$latest" "$latest.sha256" "$out_dir/" >&2 ;;
    *) die "source must be s3://bucket/prefix or gs://bucket/prefix" ;;
  esac
  local file
  file="$out_dir/$(basename "$latest")"
  (cd "$out_dir" && sha256sum -c "$(basename "$file").sha256" >&2) || die "checksum mismatch"
  log "fetched $latest"
  echo "$file"
}

load() {
  local file="$1"
  [[ -f "$file" ]] || die "no such file: $file"
  gzip -t "$file" || die "not a valid gzip file: $file"
  command -v mysql >/dev/null || die "mysql client not found"
  log "loading $file into ${MYSQL_HOST:-mysql} (tables in the dump are dropped and recreated)"
  zcat "$file" | MYSQL_PWD="$(password)" mysql \
    -h "${MYSQL_HOST:-mysql}" -P "${MYSQL_PORT:-3306}" -u "${MYSQL_USER:-admin}"
  log "done"
}

require_yes() { [[ "${1:-}" == "--yes" ]] || die "this replaces data in the database; add --yes"; }

case "${1:-}" in
  fetch)  [[ $# -eq 3 ]] || { usage; exit 2; }; fetch "$2" "$3" ;;
  load)   [[ $# -eq 3 ]] || { usage; exit 2; }; require_yes "$3"; load "$2" ;;
  latest) [[ $# -eq 3 ]] || { usage; exit 2; }; require_yes "$3"; tmp="$(mktemp -d)"; load "$(fetch "$2" "$tmp")"; rm -rf "$tmp" ;;
  -h|--help) usage; exit 0 ;;
  *) usage; exit 2 ;;
esac
