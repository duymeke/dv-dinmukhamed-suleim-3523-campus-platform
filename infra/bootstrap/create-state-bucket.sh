#!/usr/bin/env bash
# One-time bootstrap of the Terraform state bucket, with the AWS CLI.
#
# Why not Terraform: in AWS Academy Learner Lab a service control policy denies
# s3:GetBucketObjectLockConfiguration, and the Terraform aws_s3_bucket resource
# always reads it, so it fails right after creating the bucket.
#
# Usage: infra/bootstrap/create-state-bucket.sh     (safe to run again)
set -euo pipefail

BUCKET="dv-dinmukhamed-suleim-3523-tfstate"
REGION="${AWS_REGION:-us-east-1}"

if aws s3api head-bucket --bucket "$BUCKET" 2>/dev/null; then
  echo "bucket exists: $BUCKET"
else
  aws s3api create-bucket --bucket "$BUCKET" --region "$REGION" >/dev/null
  echo "created: $BUCKET"
fi

aws s3api put-bucket-versioning --bucket "$BUCKET" \
  --versioning-configuration Status=Enabled
aws s3api put-bucket-encryption --bucket "$BUCKET" --server-side-encryption-configuration \
  '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}'
aws s3api put-public-access-block --bucket "$BUCKET" --public-access-block-configuration \
  BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
aws s3api put-bucket-tagging --bucket "$BUCKET" \
  --tagging 'TagSet=[{Key=project,Value=dv-dinmukhamed-suleim-3523}]'
echo "state bucket ready: versioned, encrypted, not public"
