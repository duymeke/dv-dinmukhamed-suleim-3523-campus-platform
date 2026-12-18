# ADR 0001: k3s on two EC2 nodes in AWS Learner Lab

- Status: accepted
- Date: 2026-12-17

## Context
The variant asks for managed Kubernetes *if credits allow*. The GCP account turned out to
be a paid account with no credits, so GKE would be billed to a personal card. AWS Academy
Learner Lab is free, but its service control policy blocks EKS cluster roles (no IAM role
creation; only the fixed `LabRole`/`LabInstanceProfile`).

## Decision
Use the allowed fallback **k3s-2-nodes**: one k3s server and one agent on private EC2
(t3.large), installed by cloud-init user data from Terraform. Ingress is the bundled
Traefik behind an ALB.

## Consequences
- + No cost to the student; everything still created by Terraform and destroyable.
- + Real failure drills are possible (stop an EC2 node).
- − The k3s server is a single control plane and also holds the databases (local volumes):
  losing *it* stops the platform. Only the agent can fail without an outage.
- − Learner Lab limits: session credentials expire every ~4 h, instances stop when the
  session ends, some read APIs are denied (S3 Object Lock, see `infra/storage.tf`).
- Moving to EKS later: replace `infra/ec2.tf` with an EKS module; manifests stay the same.
