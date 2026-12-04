#!/usr/bin/env bash
# After teardown: prove nothing of this trainee is left: EKS clusters and node groups, EC2, EBS, ENIs, NAT gateways,
# Elastic IPs, VPCs, internet gateways, security groups, launch templates, load balancers, CloudWatch log groups,
# CloudFormation stacks, S3 buckets, IAM roles and instance profiles.
#   eksctl delete cluster -f <config> --wait
#   TRAINEE=<name> AWS_PROFILE=<profile> AWS_REGION=<region> scripts/aws/verify-empty.sh
#   -> PASS/FAIL lines, then RESULT PASS|FAIL (exit 0|1). Read-only calls only.
set -uo pipefail
source "$(dirname "$0")/lib.sh"
need_aws "verify-empty"
inventory
result "verify-empty $TRAINEE in $AWS_REGION"
