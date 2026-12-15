#!/usr/bin/env bash
# Checks that the app is alive, ready and fast enough.
#
# Usage: ops/healthcheck.sh [-r retries] [-t max_ms] <base-url>
#   e.g. ops/healthcheck.sh http://34.1.2.3      (the Ingress)
#        ops/healthcheck.sh -r 10 http://localhost:8000
# Exit codes: 0 healthy, 1 unhealthy, 2 bad usage.
set -euo pipefail

usage() { sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//' >&2; }
retries=3 max_ms=800
while getopts ":r:t:h" opt; do
  case "$opt" in
    r) retries="$OPTARG" ;;
    t) max_ms="$OPTARG" ;;
    h) usage; exit 0 ;;
    *) usage; exit 2 ;;
  esac
done
shift $((OPTIND - 1))
[[ $# -eq 1 ]] || { usage; exit 2; }
base="${1%/}"

check() { # path, expected text
  local out code ms
  out="$(curl -s -o /tmp/hc.$$ -w '%{http_code} %{time_total}' --max-time 5 "$base$1")" || true
  code="${out% *}"; ms="$(awk -v t="${out#* }" 'BEGIN{printf "%d", t*1000}')"
  if [[ "$code" == 200 ]] && grep -q "$2" /tmp/hc.$$; then
    if ((ms > max_ms)); then echo "SLOW  $1 ${ms}ms (> ${max_ms}ms)"; rm -f /tmp/hc.$$; return 1; fi
    echo "OK    $1 ${ms}ms"; rm -f /tmp/hc.$$; return 0
  fi
  echo "FAIL  $1 HTTP $code $(head -c 200 /tmp/hc.$$ 2>/dev/null)"; rm -f /tmp/hc.$$; return 1
}

for ((i = 1; i <= retries; i++)); do
  if check /healthz '"ok"' && check /readyz '"ready":true' && check /info '"version"'; then
    echo "healthy: $(curl -s --max-time 5 "$base/info")"
    exit 0
  fi
  ((i < retries)) && { echo "retry $i/$retries in 3s"; sleep 3; }
done
echo "UNHEALTHY: $base" >&2
exit 1
