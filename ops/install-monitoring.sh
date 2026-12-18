#!/usr/bin/env bash
# Installs monitoring (run once, after ops/install-addons.sh and ops/deploy.sh):
#   kube-prometheus-stack  Prometheus + Alertmanager + Grafana (+ node/kube-state metrics)
#   mysql exporter         MySQL metrics
#   ServiceMonitor, alert rules (5xx > 5 %, p95 > 800 ms), Grafana dashboard
#   ClickHouse "reader" user (SELECT only) for the Grafana ClickHouse panel
# Usage: ops/install-monitoring.sh
# Grafana: kubectl -n monitoring port-forward svc/dv-dinmukhamed-suleim-3523-mon-grafana 3000:80
set -euo pipefail

usage() { sed -n '2,9p' "$0" | sed 's/^# \{0,1\}//' >&2; }
[[ "${1:-}" == "-h" || "${1:-}" == "--help" ]] && { usage; exit 0; }
for t in kubectl helm; do command -v "$t" >/dev/null || { echo "$t not found" >&2; exit 1; }; done

P=dv-dinmukhamed-suleim-3523
cd "$(dirname "$0")/.."

kubectl create namespace monitoring --dry-run=client -o yaml | kubectl apply -f -
kubectl apply -f monitoring/secrets.yaml
for s in "$P-grafana-admin" "$P-grafana-datasources" "$P-mysql-exporter"; do
  kubectl -n monitoring wait --for=condition=Ready "externalsecret/$s" --timeout=120s
done

# ClickHouse read-only user for Grafana (password from the synced Kubernetes Secret)
reader_pw="$(kubectl -n "$P" get secret "$P-clickhouse" -o jsonpath='{.data.reader-password}' | base64 -d)"
kubectl -n "$P" exec -i "$P-clickhouse-0" -- clickhouse-client --multiquery <<SQL
CREATE USER IF NOT EXISTS reader IDENTIFIED WITH sha256_password BY '$reader_pw';
ALTER USER reader IDENTIFIED WITH sha256_password BY '$reader_pw';
GRANT SELECT ON internships.* TO reader;
SQL
unset reader_pw
echo "ClickHouse user reader: SELECT on internships.*"

helm repo add prometheus-community https://prometheus-community.github.io/helm-charts >/dev/null
helm repo update >/dev/null
helm upgrade --install "$P-mon" prometheus-community/kube-prometheus-stack \
  --namespace monitoring -f monitoring/kube-prometheus-values.yaml --wait --timeout 10m
helm upgrade --install "$P-mysql-exporter" prometheus-community/prometheus-mysql-exporter \
  --namespace monitoring -f monitoring/mysql-exporter-values.yaml --wait --timeout 5m

kubectl apply -f monitoring/monitoring.yaml -f monitoring/dashboard.yaml
kubectl -n monitoring get pods
echo "Grafana: kubectl -n monitoring port-forward svc/$P-mon-grafana 3000:80  -> http://localhost:3000 (admin / grafana-admin-password)"
echo "Prometheus: kubectl -n monitoring port-forward svc/$P-prometheus 9090:9090  (the chart trims its base name to 26 chars)"
