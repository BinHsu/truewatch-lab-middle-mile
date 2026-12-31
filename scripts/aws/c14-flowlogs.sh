#!/usr/bin/env bash
# Chapter 14 (optional): VPC flow logs as an AWS-native perimeter record, on the trainee's own node network
# interfaces only (never a subnet or VPC: the default VPC is shared with other people's resources).
#   TRAINEE=<you> AWS_PROFILE=<p> AWS_REGION=<r> scripts/aws/c14-flowlogs.sh up         # log group, role, flow logs
#   TRAINEE=<you> AWS_PROFILE=<p> AWS_REGION=<r> scripts/aws/c14-flowlogs.sh join <m>   # probe <m>, then join it
#   TRAINEE=<you> AWS_PROFILE=<p> AWS_REGION=<r> scripts/aws/c14-flowlogs.sh down       # delete all three
# What up creates, named tw-mile-<you>-c14-* and tagged Owner/Purpose/tw-poc: CloudWatch log group
# tw-mile-<you>-c14-flowlogs (retention 1 day); IAM role tw-mile-<you>-c14-flowlogs-role (trust
# vpc-flow-logs.amazonaws.com) with one inline policy that may write only to that log group; one flow log per network
# interface attached to the nodes of tw-mile-<you>-c12 (traffic ALL, 60 s aggregation). Re-running up adds flow logs
# for interfaces attached since (the VPC CNI attaches more as pods start).
# Why the join works without exposing anything to the internet: the probe Job runs on the node that does not run
# the app (scripts/aws/eks-job.py), so each request leaves one node's interface and enters the other's; the flow
# record's srcaddr + srcport is the client IP + port NetFlowScout saw in the app pod (scripts/aws/flowlog-join.py).
# AWS documents flow log delivery as best effort, usually within minutes: join polls for up to 12 minutes.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
CLUSTER="${AWS_PREFIX}c12"; LG="${AWS_PREFIX}c14-flowlogs"; FROLE="${AWS_PREFIX}c14-flowlogs-role"
STATE="${AWS_STATE:-$ROOT/.tools/run/aws-$TRAINEE}"
TAGS_IAM=(Key=Owner,Value="$TRAINEE" Key=Purpose,Value="$PURPOSE" Key=tw-poc,Value="$TW_POC")
a() { aws --region "$AWS_REGION" "$@"; }
t0=$(date +%s); step() { echo "INFO [$(( $(date +%s) - t0 )) s] $*"; }
die() { echo "FAIL $*"; exit 1; }
missing() { grep -qE 'NotFound|NoSuchEntity|does not exist' <<<"$1"; }
role_owner() { aws iam list-role-tags --role-name "$1" --output text --query "Tags[?Key=='Owner'].Value" 2>/dev/null || true; }

up() {
  local acct out enis have new
  acct=$(a sts get-caller-identity --output text --query Account) || die "AWS credentials do not answer"
  [ -z "${EXPECT_ACCOUNT:-}" ] || [ "$acct" = "$EXPECT_ACCOUNT" ] || die "account is not EXPECT_ACCOUNT"
  if ! out=$(a logs describe-log-groups --log-group-name-prefix "$LG" --output text --query "logGroups[?logGroupName=='$LG'].logGroupName" 2>&1); then
    die "describe-log-groups: $out"; fi
  if [ "$out" != "$LG" ]; then
    a logs create-log-group --log-group-name "$LG" --tags "Owner=$TRAINEE,Purpose=$PURPOSE,tw-poc=$TW_POC"
    a logs put-retention-policy --log-group-name "$LG" --retention-in-days 1
    step "created log group $LG (retention 1 day)"
  fi
  if out=$(aws iam get-role --role-name "$FROLE" 2>&1); then
    [ "$(role_owner "$FROLE")" = "$TRAINEE" ] || die "IAM role $FROLE exists without Owner=$TRAINEE: not ours, stopping"
  else
    missing "$out" || die "get-role $FROLE: $out"
    aws iam create-role --role-name "$FROLE" --description "course chapter 14, $TW_POC" --tags "${TAGS_IAM[@]}" \
      --assume-role-policy-document '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Service":"vpc-flow-logs.amazonaws.com"},"Action":"sts:AssumeRole","Condition":{"StringEquals":{"aws:SourceAccount":"'"$acct"'"}}}]}' >/dev/null
    step "created IAM role $FROLE"
  fi
  aws iam put-role-policy --role-name "$FROLE" --policy-name write-own-log-group --policy-document \
    '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Action":["logs:CreateLogStream","logs:PutLogEvents","logs:DescribeLogStreams"],"Resource":["arn:aws:logs:'"$AWS_REGION:$acct:log-group:$LG"'","arn:aws:logs:'"$AWS_REGION:$acct:log-group:$LG"':*"]},{"Effect":"Allow","Action":"logs:DescribeLogGroups","Resource":"*"}]}'
  # the node interfaces: every interface attached to a running instance of our cluster (tag set by EKS)
  local inst; inst=$(a ec2 describe-instances --filters "Name=tag:eks:cluster-name,Values=$CLUSTER" Name=instance-state-name,Values=running \
           --output text --query 'Reservations[].Instances[].InstanceId' | tr '\t' ',')
  [ -n "$inst" ] && [ "$inst" != None ] || die "no running node of $CLUSTER: run CHAPTER=12 scripts/aws/eks-updown.sh up first"
  enis=$(a ec2 describe-network-interfaces --filters "Name=attachment.instance-id,Values=$inst" \
           --output text --query 'NetworkInterfaces[].NetworkInterfaceId' | tr '\t' '\n' | grep . | sort -u)
  have=$(a ec2 describe-flow-logs --filter "Name=log-group-name,Values=$LG" --output text --query 'FlowLogs[].ResourceId' | tr '\t' '\n' | sort -u)
  new=$(comm -23 <(printf '%s\n' "$enis") <(printf '%s\n' "$have") | grep . || true)
  if [ -n "$new" ]; then
    a ec2 create-flow-logs --resource-type NetworkInterface --resource-ids $(tr '\n' ' ' <<<"$new") --traffic-type ALL \
      --log-destination-type cloud-watch-logs --log-group-name "$LG" \
      --deliver-logs-permission-arn "arn:aws:iam::$acct:role/$FROLE" --max-aggregation-interval 60 \
      --tag-specifications "ResourceType=vpc-flow-log,Tags=[{Key=Owner,Value=$TRAINEE},{Key=Purpose,Value=$PURPOSE},{Key=tw-poc,Value=$TW_POC},{Key=Name,Value=$LG}]" \
      --output text --query 'Unsuccessful[].Error.Message' | grep -v '^$' && die "create-flow-logs reported failures (above)" || true
    step "flow logs on $(grep -c . <<<"$new") node interface(s): $(echo $new)"
  else step "every node interface already has a flow log"; fi
}

join() {
  local m="${1:-}" since ok=0
  case "$m" in [0-9a-f][0-9a-f]) ;; *) die "marker must be two hex characters" ;; esac
  # AWS begins to record about a minute after a flow log is made, and a request before that is never found (real run
  # 2026-12-31: probe 55 s too early, then 12 minutes of waiting for nothing). So wait for the first record, up to 5 min.
  local i n=0; for i in $(seq "${FLOW_WAIT_TRIES:-20}"); do
    n=$(a logs describe-log-streams --log-group-name "$LG" --output text --query 'length(logStreams)' 2>/dev/null || echo 0)
    [ "${n:-0}" -gt 0 ] && break; step "AWS has not recorded anything yet (try $i), waiting 15 s"; sleep "${FLOW_WAIT_SLEEP:-15}"
  done
  [ "${n:-0}" -gt 0 ] || die "no flow record in $LG yet: run join again in a few minutes"
  since=$(( $(date +%s) * 1000 - 60000 ))
  MM_TARGET=eks bash "$ROOT/scripts/mm/probe.sh" "$m" || die "probe $m did not join 3/3 in Kafka"
  local dump="$ROOT/.tools/run/$TRAINEE/kafka-dump.txt" ev="$STATE/flowlog-$m.json"
  for i in $(seq 24); do   # up to 12 min: delivery delay
    a logs filter-log-events --log-group-name "$LG" --start-time "$since" --output json > "$ev"
    if python3 -I "$ROOT/scripts/aws/flowlog-join.py" "$dump" "$ev" --trace-prefix "5eed$m"; then ok=1; break; fi
    step "not all probe requests are in the flow logs yet (try $i of 24), waiting 30 s"; sleep 30
  done
  [ "$ok" = 1 ] && echo "RESULT PASS flowlog join $m" || { echo "RESULT FAIL flowlog join $m (after 12 min)"; exit 1; }
}

down() {
  local out ids p
  # by all three tags, not by Owner alone: the flow logs of chapter 19 (tw-poc=mile-week4) belong to the same trainee
  ids=$( (a ec2 describe-flow-logs --filter "Name=tag:Owner,Values=$TRAINEE" "Name=tag:Purpose,Values=$PURPOSE" "Name=tag:tw-poc,Values=$TW_POC" --output text \
            --query "FlowLogs[?Tags[?Key=='Owner'&&Value=='$TRAINEE']].FlowLogId";
          a ec2 describe-flow-logs --filter "Name=log-group-name,Values=$LG" --output text --query 'FlowLogs[].FlowLogId') \
        | tr '\t' '\n' | grep -v '^None$' | grep . | sort -u || true)
  if [ -n "$ids" ]; then
    a ec2 delete-flow-logs --flow-log-ids $(tr '\n' ' ' <<<"$ids") --output text --query 'Unsuccessful[].Error.Message' \
      | grep -v '^$' && die "delete-flow-logs reported failures (above)" || true
    step "flow logs deleted: $(echo $ids)"
  else step "no flow log of $TRAINEE"; fi
  out=$(a logs describe-log-groups --log-group-name-prefix "$LG" --output text --query "logGroups[?logGroupName=='$LG'].logGroupName")
  if [ "$out" = "$LG" ]; then a logs delete-log-group --log-group-name "$LG"; step "log group $LG deleted"; fi
  if out=$(aws iam get-role --role-name "$FROLE" 2>&1); then
    [ "$(role_owner "$FROLE")" = "$TRAINEE" ] || die "IAM role $FROLE has no Owner=$TRAINEE: not ours, not deleting"
    for p in $(aws iam list-role-policies --role-name "$FROLE" --output text --query 'PolicyNames[]'); do
      aws iam delete-role-policy --role-name "$FROLE" --policy-name "$p"
    done
    aws iam delete-role --role-name "$FROLE"; step "IAM role $FROLE deleted"
  else missing "$out" || die "get-role $FROLE: $out"; fi
}

case "${1:-}" in up) up ;; join) join "${2:-}" ;; down) down ;; *) echo "usage: $0 up|join <marker>|down"; exit 2 ;; esac
