# ADR 0004: MySQL backups to S3 with lifecycle retention

- Status: accepted
- Date: 2026-12-17

## Context
Variant: backups daily at `14 3 * * *` UTC, kept 30 days. MySQL runs self-hosted on a
local volume of one node, so the volume is not a backup.

## Decision
- CronJob: init container (mysql image, `backup` user) runs `mysqldump --single-transaction`
  → gzip → sha256; second container (aws-cli, node role) uploads to
  `s3://dv-dinmukhamed-suleim-3523-backups/mysql/`.
- Retention is an **S3 lifecycle rule (30 days)**, not a script, so it works even if jobs fail.
- Restore: `k8s/jobs/restore.yaml` fetches the newest dump, verifies the checksum, loads it
  as `admin`. Tested in the drill (delete → restore → data back).
- Alert `BackupFailed` fires if the job fails.

## Consequences
- + Logical dumps are small (KBs here), portable and easy to test.
- − RPO up to 24 h; no point-in-time recovery (would need binlog shipping).
- Found in the drill: a failed first attempt left a 20-byte file next to the good one;
  `backup.sh` now deletes a partial dump on any error.
