#!/usr/bin/env bash
# Connects kubectl on your laptop to the private k3s cluster WITHOUT SSH:
#   1. reads the kubeconfig from the k3s server through SSM Run Command
#   2. forwards localhost:6443 to the server's API through an SSM session
#
# Usage: ops/k3s-connect.sh            (keep it running; use kubectl in another terminal)
#        export KUBECONFIG=~/.kube/dv-dinmukhamed-suleim-3523.yaml
# Needs: aws CLI with Learner Lab credentials, session-manager-plugin.
set -euo pipefail

usage() { sed -n '2,9p' "$0" | sed 's/^# \{0,1\}//' >&2; }
[[ "${1:-}" == "-h" || "${1:-}" == "--help" ]] && { usage; exit 0; }

export AWS_REGION="${AWS_REGION:-us-east-1}"
KCFG="$HOME/.kube/dv-dinmukhamed-suleim-3523.yaml"
command -v aws >/dev/null || { echo "aws CLI not found" >&2; exit 1; }
command -v session-manager-plugin >/dev/null || { echo "install session-manager-plugin first" >&2; exit 1; }

id="$(aws ec2 describe-instances \
  --filters Name=tag:role,Values=k3s-server Name=instance-state-name,Values=running \
  --query 'Reservations[0].Instances[0].InstanceId' --output text)"
[[ "$id" == i-* ]] || { echo "k3s server is not running (Learner Lab stopped?)" >&2; exit 1; }

cmd="$(aws ssm send-command --instance-ids "$id" --document-name AWS-RunShellScript \
  --parameters 'commands=["cat /etc/rancher/k3s/k3s.yaml"]' --query Command.CommandId --output text)"
aws ssm wait command-executed --command-id "$cmd" --instance-id "$id"
mkdir -p "$(dirname "$KCFG")"
aws ssm get-command-invocation --command-id "$cmd" --instance-id "$id" \
  --query StandardOutputContent --output text >"$KCFG"
chmod 600 "$KCFG"
echo "kubeconfig: $KCFG   (export KUBECONFIG=$KCFG)"

echo "forwarding localhost:6443 -> $id:6443 (Ctrl+C to stop)"
aws ssm start-session --target "$id" --document-name AWS-StartPortForwardingSession \
  --parameters '{"portNumber":["6443"],"localPortNumber":["6443"]}'
