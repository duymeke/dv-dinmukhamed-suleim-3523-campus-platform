# Infrastructure (Terraform, AWS Academy Learner Lab)

The variant asks for managed Kubernetes *if credits allow*. There are no GCP
credits and Learner Lab does not allow EKS with its fixed IAM role, so the
platform uses the allowed fallback: **k3s on 2 EC2 nodes** (see ADR 0001).

```
Internet ──:80──> ALB (public-a, public-b)
                   │ only to the nodes' security group
                   ▼
        k3s server (private-a)  ◄──►  k3s agent (private-b)
        Traefik, MySQL, ClickHouse     Traefik, app pods
                   │ outbound only
                   ▼
             NAT gateway ──> internet (packages, ECR, AWS APIs)
```

| Resource | Name |
|---|---|
| VPC `10.43.0.0/16` | `dv-dinmukhamed-suleim-3523-vpc` |
| subnets | `…-public-a/b` (10.43.0.0/24, 10.43.1.0/24), `…-private-a/b` (10.43.16.0/20, 10.43.32.0/20) |
| nodes | `…-k3s-server`, `…-k3s-agent` (t3.large, Ubuntu 24.04, no public IP, IMDSv2, encrypted disks) |
| load balancer | `dv-suleim-3523-alb` (ALB names are limited to 32 characters) |
| registry | ECR `dv-dinmukhamed-suleim-3523/internship-offers` (immutable tags, scan on push) |
| buckets | `…-backups` (expire after 30 days), `…-files`, `…-tfstate` |
| secrets | Secrets Manager `dv-dinmukhamed-suleim-3523/<name>` (values from `ops/seed-secrets.sh`) |
| logs | CloudWatch log group `/dv-dinmukhamed-suleim-3523/k8s` |

Learner Lab limits and how they are handled:
- no IAM role creation → nodes use the lab's `LabInstanceProfile`; pods reach AWS
  through the node role (IMDSv2, hop limit 2)
- credentials expire every session → nothing long-lived is stored anywhere
- the lab's service control policy denies reading S3 Object Lock settings, so buckets
  are created by the AWS CLI inside Terraform (`terraform_data`) and configured by Terraform
- instances stop when the lab session ends → k3s and all pods come back on the next start

## Deploy from zero

```bash
# Learner Lab: Start Lab -> AWS Details -> AWS CLI: paste into ~/.aws/credentials
aws sts get-caller-identity                     # check the session works

infra/bootstrap/create-state-bucket.sh                      # once: state bucket (AWS CLI, see the script)
cd infra && terraform init && terraform apply              # ~5 min, then ~5 min of node bootstrap
../ops/seed-secrets.sh                                      # random secret values
../ops/k3s-connect.sh                                       # keep running
KUBECONFIG=~/.kube/dv-dinmukhamed-suleim-3523.yaml kubectl get nodes -o wide
curl "$(terraform output -raw app_url)/healthz"             # after the app is deployed
terraform plan                                              # must say: No changes
```

Prove the database and nodes are not reachable from the internet:
`nc -zv -w 5 <node private IP> 3306` from the laptop times out (private subnet,
no public IP, no security-group rule).

## Destroy

```bash
terraform destroy    # everything except the state bucket
aws s3 rb s3://dv-dinmukhamed-suleim-3523-tfstate --force   # at the very end
```
