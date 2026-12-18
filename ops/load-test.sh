#!/usr/bin/env bash
# Generates load INSIDE the cluster (no internet latency) to show the HPA scaling
# out at 70 % CPU. Runs N busybox pods in their own namespace that call the app
# through Traefik (the same path as real users; the app's NetworkPolicy allows it).
#
# Usage: ops/load-test.sh start [workers=6]   then watch:
#          kubectl -n dv-dinmukhamed-suleim-3523 get hpa -w   (and get pods -o wide)
#        ops/load-test.sh stop
set -euo pipefail

usage() { sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//' >&2; }
P=dv-dinmukhamed-suleim-3523
NS=load-test
TARGET=http://traefik.kube-system.svc.cluster.local
case "${1:-}" in
  start)
    n="${2:-6}"
    [[ "$n" =~ ^[0-9]+$ && "$n" -ge 1 && "$n" -le 20 ]] || { echo "workers: 1-20" >&2; exit 2; }
    kubectl create namespace "$NS" --dry-run=client -o yaml | kubectl apply -f -
    kubectl -n "$NS" create deployment "$P-load" --image=busybox:1.36 --replicas="$n" \
      --dry-run=client -o yaml -- sh -c \
      "while true; do wget -q -O /dev/null $TARGET/api/items; wget -q -O /dev/null $TARGET/; done" \
      | kubectl apply -f -
    echo "load started with $n workers; watch: kubectl -n $P get hpa -w" ;;
  stop)
    kubectl delete namespace "$NS" --ignore-not-found
    echo "load stopped; the HPA scales back down after the 2 min stabilization window" ;;
  *) usage; exit 2 ;;
esac
