#!/usr/bin/env bash
# Deploys the whole app stack (k8s/) with one image tag and waits for the rollout.
#
# Usage: ops/deploy.sh <image-tag>           e.g. ops/deploy.sh 3f2c1ab   or  v0.1.0
#        ops/deploy.sh <image-tag> --dry-run  print the rendered manifests only
# Env:   ECR_REPOSITORY (default: looked up with the aws CLI)
# Roll back: kubectl -n dv-dinmukhamed-suleim-3523 rollout undo deploy/dv-dinmukhamed-suleim-3523-app
set -euo pipefail

usage() { sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//' >&2; }
[[ $# -ge 1 && "$1" != -h && "$1" != --help ]] || { usage; exit 2; }
TAG="$1"
[[ "$TAG" =~ ^[A-Za-z0-9._-]+$ && "$TAG" != latest ]] || { echo "bad tag: $TAG (and never 'latest')" >&2; exit 2; }

P=dv-dinmukhamed-suleim-3523
cd "$(dirname "$0")/.."
REPO="${ECR_REPOSITORY:-$(aws ecr describe-repositories --repository-names "$P/internship-offers" \
  --query 'repositories[0].repositoryUri' --output text)}"

rendered="$(kubectl kustomize --load-restrictor LoadRestrictionsNone k8s \
  | sed -e "s|APP_IMAGE|$REPO:$TAG|" -e "s|APP_VERSION_VALUE|$TAG|")"

if [[ "${2:-}" == "--dry-run" ]]; then
  printf '%s\n' "$rendered"
  exit 0
fi

printf '%s\n' "$rendered" | kubectl apply -f -
kubectl -n "$P" annotate deploy "$P-app" kubernetes.io/change-cause="deploy $TAG" --overwrite >/dev/null
kubectl -n "$P" rollout status statefulset/"$P-mysql" --timeout=5m
kubectl -n "$P" rollout status deploy/"$P-app" --timeout=5m
kubectl -n "$P" get pods -o wide
