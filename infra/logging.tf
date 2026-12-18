# Variant logging stack: Fluent Bit -> cloud logging (here: Amazon CloudWatch Logs).
resource "aws_cloudwatch_log_group" "k8s" {
  name              = "/${var.prefix}/k8s"
  retention_in_days = var.log_retention_days
}
