# Drills (evidence for the report)

## Results (2026-12-18)

| Drill | Result |
|---|---|
| HPA at 70 % CPU | 8 load workers: CPU 422 % of request, replicas 2 → 6 (max) in ~1 min |
| Node failure, run 1 | app down ~6 min: single Traefik on the stopped node, 300 s eviction |
| Node failure, run 2 (after ADR 0006) | 8 failed probes in ~15 s, then only 200; pods moved in ~30 s |
| Rolling update / rollback | `ops/ssm-rollout.sh 18c419818758` then `--undo` → back to v0.2.0 |
| Backup → delete → restore | data deleted (`204`, `[]`), restore from S3 with checksum, data back |
| Secret rotation | 5/5 steps, old password rejected, app healthy (one 502 during rollout → preStop added) |
| Alert | MySQL scaled to 0: `AppDatabaseDown`, `HighErrorRate`, `HighLatencyP95` Pending → Firing |
| Request tracing | `demo-defense-1` found in CloudWatch: pod, path, status 200, 5.6 ms |
| DB not reachable from laptop | `nc 10.43.28.3 3306` → timed out; nodes have no public IP |


All commands run from the repo root with kubectl connected (`ops/k3s-connect.sh`) and
`NS=dv-dinmukhamed-suleim-3523`, `URL=<app_url from terraform output>`.

## 1. HPA scale-out at 70 % CPU

```bash
ops/load-test.sh start 8
kubectl -n $NS get hpa -w          # TARGETS goes above 70%, REPLICAS 2 -> 3..6
ops/load-test.sh stop              # replicas go back to 2 after ~2-5 min
```
Evidence: `get hpa -w` output, Grafana "App replicas" panel.

## 2. Node failure (k3s-2-nodes)

```bash
kubectl get pods -n $NS -o wide                          # app pods on both nodes
AGENT=$(cd infra && terraform output -raw agent_instance_id)
aws ec2 stop-instances --instance-ids $AGENT             # kill the agent node
kubectl get nodes -w                                     # agent -> NotReady (~40 s)
while true; do curl -s -o /dev/null -w "%{http_code} " $URL/healthz; sleep 1; done
                                                         # keeps answering 200
kubectl get pods -n $NS -o wide                          # pods rescheduled on the server
aws ec2 start-instances --instance-ids $AGENT            # bring it back
```
MySQL and ClickHouse live on the server node (local volumes), so this drill stops
the agent. Losing the server node is the known single point of failure (ADR 0001).

First run (2026-12-18): the app was unreachable for ~6 min although 3 app pods on
the server were healthy. Cause: k3s runs ONE Traefik replica, and it was on the
agent; Kubernetes evicts pods from an unreachable node only after 300 s.
Fix: `k8s/cluster/traefik-ha.yaml` (2 Traefik replicas on different nodes, PDB)
and 30 s tolerations for the app and Traefik. Second run: the app kept answering.

## 3. Rolling update and rollback

```bash
# any merge to main deploys a new image (CD); then:
kubectl -n $NS rollout history deploy/$NS-app
ops/ssm-rollout.sh --undo                 # or Actions -> rollback -> Run workflow
curl -s $URL/info                         # version is the previous one
```

## 4. Backup and restore

```bash
kubectl -n $NS create job --from=cronjob/$NS-backup backup-manual-1
kubectl -n $NS logs -f job/backup-manual-1 --all-containers
aws s3 ls s3://dv-dinmukhamed-suleim-3523-backups/mysql/
curl -s $URL/api/items                                   # note the data
curl -s -X DELETE $URL/api/items/1                       # "lose" data
kubectl -n $NS apply -f k8s/jobs/restore.yaml
kubectl -n $NS logs -f job/$NS-restore --all-containers
curl -s $URL/api/items                                   # data is back
```

## 5. Secret rotation

```bash
ops/rotate-db-password.sh $URL
```
New value in Secrets Manager -> MySQL `ALTER USER` -> External Secrets re-sync ->
rolling restart -> app healthy, the old password is rejected.

## 6. Trigger an alert on purpose (HighErrorRate > 5 %)

```bash
ops/load-test.sh start 2
kubectl -n $NS scale statefulset $NS-mysql --replicas=0  # DB gone -> /api/items 5xx
# Prometheus: kubectl -n monitoring port-forward svc/dv-dinmukhamed-suleim-3523-prometheus 9090:9090
# http://localhost:9090/alerts -> HighErrorRate Pending, then Firing after 2 min
kubectl -n $NS scale statefulset $NS-mysql --replicas=1  # recover
ops/load-test.sh stop
```

## 7. Follow one request in the logs

```bash
curl -s -H 'x-request-id: demo-defense-1' $URL/api/items >/dev/null
sleep 20
ops/find-request.sh demo-defense-1
```
