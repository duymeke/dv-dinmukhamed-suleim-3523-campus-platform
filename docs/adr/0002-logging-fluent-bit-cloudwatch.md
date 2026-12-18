# ADR 0002: Logging with Fluent Bit to CloudWatch Logs

- Status: accepted
- Date: 2026-12-18

## Context
Variant logging stack: *cloud logging + Fluent Bit*. Logs must survive pod restarts and
node loss, and one request must be traceable across pods.

## Decision
Fluent Bit DaemonSet tails container logs, adds Kubernetes metadata, merges the app's JSON
fields and ships to the CloudWatch log group `/dv-dinmukhamed-suleim-3523/k8s` (one stream
per pod). The app writes one JSON line per request with `request_id` (taken from
`x-request-id` or generated). `ops/find-request.sh` runs a Logs Insights query by id.

**Retention: 14 days.** Long enough to investigate an incident found by a weekly review or
a failed nightly backup, short enough to keep CloudWatch storage cost near zero; the
longer-lived record of data is the 30-day backup, not the logs.

## Consequences
- + Managed storage and search, no Elasticsearch/Loki to run on two small nodes.
- + Auth through the node role (IMDSv2, hop limit 2), no keys.
- − Vendor-specific query language; ~1 minute ingestion delay.
