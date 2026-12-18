#!/usr/bin/env bash
# Installs cluster add-ons (run once after the cluster is up, safe to re-run):
#   traefik HA         2 ingress replicas on different nodes (k8s/cluster/traefik-ha.yaml)
#   external-secrets   copies AWS Secrets Manager values into Kubernetes Secrets
# Usage: ops/install-addons.sh
# Needs: kubectl connected (ops/k3s-connect.sh), helm.
set -euo pipefail

usage() { sed -n '2,6p' "$0" | sed 's/^# \{0,1\}//' >&2; }
[[ "${1:-}" == "-h" || "${1:-}" == "--help" ]] && { usage; exit 0; }
for t in kubectl helm; do command -v "$t" >/dev/null || { echo "$t not found" >&2; exit 1; }; done
cd "$(dirname "$0")/.."

# k3s re-renders its bundled Traefik chart with these values
kubectl apply -f k8s/cluster/traefik-ha.yaml

helm repo add external-secrets https://charts.external-secrets.io >/dev/null
helm repo update >/dev/null

helm upgrade --install external-secrets external-secrets/external-secrets \
  --namespace external-secrets --create-namespace \
  --set installCRDs=true \
  --set resources.requests.cpu=20m --set resources.requests.memory=64Mi \
  --wait --timeout 5m

kubectl wait --for=condition=Established crd/externalsecrets.external-secrets.io --timeout=120s
echo "add-ons ready"
