# Two private buckets: MySQL backups (variant retention 30 days) and offer attachments.
#
# Learner Lab note: the aws_s3_bucket resource cannot be used, because it always
# reads the bucket's Object Lock configuration, which the lab's service control
# policy denies. So the bucket itself is created and deleted by the AWS CLI inside
# terraform_data, and EVERY setting of the bucket is still managed by Terraform
# with the dedicated aws_s3_bucket_* resources below.

locals {
  buckets = {
    backups = "${var.prefix}-backups"
    files   = "${var.prefix}-files"
  }
}

resource "terraform_data" "bucket" {
  for_each = local.buckets
  input    = { name = each.value, region = var.region }

  provisioner "local-exec" {
    command = "aws s3api head-bucket --bucket ${self.input.name} 2>/dev/null || aws s3api create-bucket --bucket ${self.input.name} --region ${self.input.region}"
  }

  provisioner "local-exec" {
    when    = destroy
    command = "aws s3 rb s3://${self.input.name} --force"
  }
}

resource "aws_s3_bucket_public_access_block" "this" {
  for_each                = terraform_data.bucket
  bucket                  = each.value.input.name
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

#trivy:ignore:AVD-AWS-0132 Learner Lab: SSE-S3 (AES256) instead of a customer-managed KMS key
resource "aws_s3_bucket_server_side_encryption_configuration" "this" {
  for_each = terraform_data.bucket
  bucket   = each.value.input.name
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_versioning" "files" {
  bucket = terraform_data.bucket["files"].input.name
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "backups" {
  bucket = terraform_data.bucket["backups"].input.name

  rule {
    id     = "expire-backups"
    status = "Enabled"
    filter {}
    expiration {
      days = var.backup_retention_days # variant: 30
    }
  }
}
