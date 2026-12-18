#!/usr/bin/env bash
# Rolls out an image tag (or undoes the last rollout) on the private k3s cluster
# through AWS SSM Run Command on the k3s server. Used by CD and by hand.
#
# Usage: ops/ssm-rollout.sh <image-tag>     set the app image to <ECR>:<image-tag>, wait
#        ops/ssm-rollout.sh --undo          kubectl rollout undo, wait
# Needs: aws CLI with credentials (Learner Lab session), region in AWS_REGION.
set -euo pipefail

usage() { sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//' >&2; }
[[ $# -eq 1 && "$1" != -h && "$1" != --help ]] || { usage; exit 2; }

P=dv-dinmukhamed-suleim-3523
NS="$P"
DEPLOY="$P-app"
export AWS_REGION="${AWS_REGION:-us-east-1}"
k="k3s kubectl -n $NS"

id="$(aws ec2 describe-instances \
  --filters Name=tag:role,Values=k3s-server Name=instance-state-name,Values=running \
  --query 'Reservations[0].Instances[0].InstanceId' --output text)"
[[ "$id" == i-* ]] || { echo "k3s server is not running (is the Learner Lab session started?)" >&2; exit 1; }

if [[ "$1" == --undo ]]; then
  cmds=("$k rollout undo deploy/$DEPLOY")
else
  TAG="$1"
  [[ "$TAG" =~ ^[A-Za-z0-9._-]+$ && "$TAG" != latest ]] || { echo "bad tag: $TAG" >&2; exit 2; }
  registry="$(aws sts get-caller-identity --query Account --output text).dkr.ecr.$AWS_REGION.amazonaws.com"
  image="$registry/$P/internship-offers:$TAG"
  # image and APP_VERSION change in ONE patch, so there is exactly one rollout
  patch="[{\"op\":\"replace\",\"path\":\"/spec/template/spec/containers/0/image\",\"value\":\"$image\"},{\"op\":\"replace\",\"path\":\"/spec/template/spec/containers/0/env/0/value\",\"value\":\"$TAG\"}]"
  cmds=("/usr/local/bin/ecr-pull-secret.sh"
        "$k patch deploy/$DEPLOY --type=json -p '$patch'"
        "$k annotate deploy/$DEPLOY kubernetes.io/change-cause='deploy $TAG' --overwrite")
fi
cmds+=("$k rollout status deploy/$DEPLOY --timeout=300s" "$k get pods -o wide")

params="$(jq -n --args '{commands: $ARGS.positional}' "${cmds[@]}")"
cmd_id="$(aws ssm send-command --instance-ids "$id" --document-name AWS-RunShellScript \
  --comment "rollout $1" --parameters "$params" --query Command.CommandId --output text)"
echo "SSM command $cmd_id on $id"

# wait up to ~6 minutes
for _ in $(seq 1 72); do
  status="$(aws ssm get-command-invocation --command-id "$cmd_id" --instance-id "$id" \
    --query Status --output text 2>/dev/null || echo Pending)"
  case "$status" in Success|Failed|Cancelled|TimedOut) break ;; esac
  sleep 5
done
aws ssm get-command-invocation --command-id "$cmd_id" --instance-id "$id" \
  --query '[StandardOutputContent, StandardErrorContent]' --output text
echo "status: $status"
[[ "$status" == Success ]]
