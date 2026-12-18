# ADR 0006: Highly available ingress (found by the node failure drill)

- Status: accepted
- Date: 2026-12-18

## Context
First node failure drill: stopping the agent made the app unreachable for ~6 minutes,
although app pods on the server were healthy. k3s runs one Traefik replica, it was on the
agent, and pods leave an unreachable node only after 300 s. Later, a rollout put both app
replicas on one node.

## Decision
- Traefik: 2 replicas, anti-affinity across nodes, PDB (`k8s/cluster/traefik-ha.yaml`).
- App and Traefik tolerate an unreachable/not-ready node for 30 s (default 300 s).
- App spread: `DoNotSchedule`, `nodeTaintsPolicy: Honor`, `matchLabelKeys: [pod-template-hash]`.
- App `preStop` sleep so Traefik stops routing before a pod exits (removes rollout 502s).

## Consequences
- Second drill: 8 failed probes in ~15 s (ALB health checks removing the node), then only 200.
- Remaining gap: the ALB needs 2–3 health checks (15 s interval) to drop a dead node;
  a shorter interval would cut this further at a small cost.
