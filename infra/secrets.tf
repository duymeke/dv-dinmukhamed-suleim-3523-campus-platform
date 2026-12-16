# Secret containers only. Values are put in OUTSIDE Terraform by
# ops/seed-secrets.sh, so no password is ever in the Terraform state or in git.
# In the cluster, External Secrets Operator copies them into Kubernetes Secrets.

locals {
  secret_names = [
    "mysql-root-password",
    "mysql-admin-password",
    "mysql-app-rw-password",
    "mysql-app-ro-password",
    "mysql-backup-password",
    "mysql-exporter-password",
    "clickhouse-password",
    "clickhouse-reader-password",
    "app-secret-key",
    "grafana-admin-password",
  ]
}

resource "aws_secretsmanager_secret" "this" {
  for_each                = toset(local.secret_names)
  name                    = "${var.prefix}/${each.value}"
  recovery_window_in_days = 0 # allow destroy + re-apply with the same names
}
