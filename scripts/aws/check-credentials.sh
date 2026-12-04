#!/usr/bin/env bash
# Chapter 11, first step: whose AWS account do these credentials reach, in which region, and can that region run the
# chapter's node type (Graviton, arm64)?
#   AWS_PROFILE=<profile> AWS_REGION=<region> [EXPECT_ACCOUNT=<12 digits>] [NODE_TYPE=t4g.small] \
#     scripts/aws/check-credentials.sh
# Prints the account id, the caller ARN's role or user name, the region and the profile; never a key or token.
set -uo pipefail
source "$(dirname "$0")/lib.sh"
NODE_TYPE="${NODE_TYPE:-t4g.small}"
command -v aws >/dev/null 2>&1 || { fail "aws CLI not on PATH"; result "check-credentials"; }
pass "aws CLI installed ($(aws --version 2>&1 | cut -d' ' -f1))"
if ! out=$(aws sts get-caller-identity --region "$AWS_REGION" --output text --query '[Account,Arn]' 2>&1); then
  fail "AWS credentials do not answer (profile ${AWS_PROFILE:-<none>}): $(printf '%s' "$out" | head -1)"
  result "check-credentials"
fi
acct=$(printf '%s' "$out" | cut -f1); arn=$(printf '%s' "$out" | cut -f2)
pass "credentials answer: account $acct, caller ${arn##*:} (profile ${AWS_PROFILE:-<none>})"
if [ -n "${EXPECT_ACCOUNT:-}" ]; then
  if [ "$acct" = "$EXPECT_ACCOUNT" ]; then pass "account is EXPECT_ACCOUNT $EXPECT_ACCOUNT"
  else fail "account $acct is not EXPECT_ACCOUNT $EXPECT_ACCOUNT (wrong profile?)"; fi
else
  info "EXPECT_ACCOUNT not set: the account above is not compared with anything"
fi
if azs=$(aws ec2 describe-availability-zones --region "$AWS_REGION" --output text \
          --query 'AvailabilityZones[?State==`available`].ZoneName' 2>&1); then
  pass "region $AWS_REGION answers: $(echo $azs | wc -w | tr -d ' ') availability zones ($(echo $azs))"
else
  fail "region $AWS_REGION does not answer: $(printf '%s' "$azs" | head -1)"
fi
if off=$(aws ec2 describe-instance-type-offerings --region "$AWS_REGION" --location-type availability-zone \
          --filters "Name=instance-type,Values=$NODE_TYPE" --output text --query 'InstanceTypeOfferings[].Location' 2>&1); then
  n=$(echo $off | wc -w | tr -d ' ')
  if [ "$n" -ge 2 ]; then pass "node type $NODE_TYPE offered in $n zones of $AWS_REGION ($(echo $off))"
  else fail "node type $NODE_TYPE offered in $n zone(s) of $AWS_REGION; EKS needs subnets in two zones"; fi
else
  fail "could not read instance type offerings: $(printf '%s' "$off" | head -1)"
fi
info "names and tags this chapter expects: prefix $AWS_PREFIX, Owner=$TRAINEE, Purpose=$PURPOSE, tw-poc=$TW_POC"
result "check-credentials"
