# Cost estimate and destruction record

## Monthly estimate (us-east-1, on-demand, 730 h)

Prices as listed on the AWS pricing pages for us-east-1. **Pricing Calculator link: [CALCULATOR LINK]**

| Item | Quantity | Unit price | Per month |
|---|---|---|---|
| EC2 t3.large (k3s server + agent) | 2 × 730 h | $0.0832 / h | $121.47 |
| EBS gp3 root volumes | 40 + 30 GB | $0.08 / GB-month | $5.60 |
| NAT gateway | 730 h + ~5 GB | $0.045 / h + $0.045 / GB | $33.08 |
| Application Load Balancer | 730 h + ~0.5 LCU | $0.0225 / h + $0.008 / LCU-h | $19.35 |
| Public IPv4 (NAT EIP + 2 ALB) | 3 × 730 h | $0.005 / h | $10.95 |
| Secrets Manager | 10 secrets | $0.40 / secret-month | $4.00 |
| CloudWatch Logs | ~2 GB ingested, 14-day retention | $0.50 / GB | $1.00 |
| ECR storage | ~1 GB | $0.10 / GB-month | $0.10 |
| S3 (backups, files, state) | < 1 GB | $0.023 / GB-month | < $0.10 |
| **Total** | | | **≈ $196 / month ≈ $6.4 / day** |

The two EC2 nodes are ~62 % of the cost, NAT + ALB + public IPs ~32 %.
Cheaper options: t3.medium nodes (−$60), Spot nodes (−~65 % on EC2), stopping nodes
outside working hours (Learner Lab already stops them when a session ends).
Actual spend for this project: Learner Lab credits only (see the lab's budget page).

## Destruction record

Run at the end, after the defence:

```bash
terraform -chdir=infra destroy          # all 50 resources
aws s3 rb s3://dv-dinmukhamed-suleim-3523-tfstate --force
aws resourcegroupstaggingapi get-resources --tag-filters Key=project,Values=dv-dinmukhamed-suleim-3523
```

| Date | What | Result |
|---|---|---|
| [DATE] | `terraform destroy` | [Destroy complete! Resources: N destroyed.] |
| [DATE] | state bucket removed | [ ] |
| [DATE] | tag search returns nothing | [ ] |
