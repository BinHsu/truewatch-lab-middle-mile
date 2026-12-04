#!/usr/bin/env bash
# Before a run: the AWS credentials answer and nothing of this trainee is left in the region (or in IAM / S3).
#   TRAINEE=<name> AWS_PROFILE=<profile> AWS_REGION=<region> scripts/aws/check-clean.sh
#   -> PASS/FAIL lines, then RESULT PASS|FAIL (exit 0|1). Read-only calls only.
set -uo pipefail
source "$(dirname "$0")/lib.sh"
need_aws "check-clean"
pass "AWS credentials answer (account $(aws sts get-caller-identity --region "$AWS_REGION" --output text --query Account), region $AWS_REGION)"
inventory
result "check-clean $TRAINEE in $AWS_REGION"
