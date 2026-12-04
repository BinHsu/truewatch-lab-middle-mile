#!/usr/bin/env bash
# Chapter 11 with the aws CLI only: an empty EKS cluster with one small arm64 (Graviton) node in the account's
# DEFAULT VPC (its public subnets give the node a public IPv4, so no VPC, NAT gateway, Elastic IP or load balancer is
# created), then the same pieces deleted. Prints how long each phase took (chapter 11 records create and delete time
# instead of a load ramp).
#   TRAINEE=<name> AWS_PROFILE=<profile> AWS_REGION=<region> scripts/aws/eks-updown.sh up      # create, kubectl get nodes
#   TRAINEE=<name> AWS_PROFILE=<profile> AWS_REGION=<region> scripts/aws/eks-updown.sh nodes   # kubectl get nodes again
#   TRAINEE=<name> AWS_PROFILE=<profile> AWS_REGION=<region> scripts/aws/eks-updown.sh down    # delete everything, wait
# What it creates, all named $AWS_PREFIX (tw-mile-<trainee>-) and tagged Owner/Purpose/tw-poc:
#   IAM roles <prefix>c11-cluster-role (AmazonEKSClusterPolicy) and <prefix>c11-node-role (AmazonEKSWorkerNodePolicy,
#   AmazonEKS_CNI_Policy, AmazonEC2ContainerRegistryReadOnly); launch template <prefix>c11-lt (20 GiB gp3 root, tags
#   copied onto the instance and its volume, IMDSv2); EKS cluster <prefix>c11 (standard support only, public endpoint,
#   no control-plane logs); managed node group <prefix>c11-ng1 (1 x $NODE_TYPE). EKS itself adds the cluster security
#   group, its ENIs, the node's Auto Scaling group and instance profile; it removes them when the cluster and node
#   group are deleted. Re-running up or down continues where the last run stopped.
# down deletes only objects whose Owner tag is $TRAINEE (IAM roles: name and tag). The kubeconfig goes to
# .tools/run/aws-<trainee>/kubeconfig (git-ignored); ~/.kube/config is not touched.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
KUBECTL="${KUBECTL:-$( [ -x "$ROOT/.tools/bin/kubectl" ] && echo "$ROOT/.tools/bin/kubectl" || echo kubectl)}"
K8S_VERSION="${K8S_VERSION:-1.35}"             # EKS standard support until 2027-03-27
NODE_TYPE="${NODE_TYPE:-t4g.small}"
AMI_TYPE="${AMI_TYPE:-AL2023_ARM_64_STANDARD}"
AWS_CLI_PIN="${AWS_CLI_PIN:-2.37.5}"
CLUSTER="${AWS_PREFIX}c11"; NG="${CLUSTER}-ng1"; LT="${CLUSTER}-lt"
CROLE="${CLUSTER}-cluster-role"; NROLE="${CLUSTER}-node-role"
STATE="${AWS_STATE:-$ROOT/.tools/run/aws-$TRAINEE}"; KCFG="$STATE/kubeconfig"
TAGS_KV="Owner=$TRAINEE,Purpose=$PURPOSE,tw-poc=$TW_POC"
TAGS_IAM=(Key=Owner,Value="$TRAINEE" Key=Purpose,Value="$PURPOSE" Key=tw-poc,Value="$TW_POC")
a() { aws --region "$AWS_REGION" "$@"; }
t0=$(date +%s); step() { echo "INFO [$(( $(date +%s) - t0 )) s] $*"; }
die() { echo "FAIL $*"; exit 1; }
missing() { grep -qE 'NotFound|NoSuchEntity|does not exist|InvalidLaunchTemplateName' <<<"$1"; }

v=$(aws --version 2>&1 | cut -d' ' -f1)
[ "$v" = "aws-cli/$AWS_CLI_PIN" ] || die "aws CLI is $v, this chapter is pinned to aws-cli/$AWS_CLI_PIN (set AWS_CLI_PIN to override)"
acct=$(a sts get-caller-identity --output text --query Account) || die "AWS credentials do not answer"
[ -z "${EXPECT_ACCOUNT:-}" ] || [ "$acct" = "$EXPECT_ACCOUNT" ] || die "account $acct is not EXPECT_ACCOUNT $EXPECT_ACCOUNT"

trust() { printf '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Service":"%s"},"Action":["sts:AssumeRole"%s]}]}' "$1" "$2"; }
role_owner() { aws iam list-role-tags --role-name "$1" --output text --query "Tags[?Key=='Owner'].Value" 2>/dev/null || true; }
ensure_role() {  # name service extra-actions policy...
  local name=$1 svc=$2 extra=$3 out; shift 3
  if out=$(aws iam get-role --role-name "$name" 2>&1); then
    [ "$(role_owner "$name")" = "$TRAINEE" ] || die "IAM role $name exists without Owner=$TRAINEE: not ours, stopping"
  else
    missing "$out" || die "get-role $name: $out"
    aws iam create-role --role-name "$name" --assume-role-policy-document "$(trust "$svc" "$extra")" \
      --description "course chapter 11, $TW_POC" --tags "${TAGS_IAM[@]}" >/dev/null
    step "created IAM role $name"
  fi
  local p; for p in "$@"; do aws iam attach-role-policy --role-name "$name" --policy-arn "arn:aws:iam::aws:policy/$p" >/dev/null; done
}
cluster_owner() { a eks describe-cluster --name "$CLUSTER" --output text --query 'cluster.tags.Owner' 2>&1; }

up() {
  local vpc subnets out
  vpc=$(a ec2 describe-vpcs --filters Name=is-default,Values=true --output text --query 'Vpcs[0].VpcId')
  [ -n "$vpc" ] && [ "$vpc" != None ] || die "no default VPC in $AWS_REGION; this chapter does not create one"
  # default subnets with public IPv4 on launch, in zones that offer the node type; use1-az3 cannot host EKS
  subnets=$(a ec2 describe-subnets --filters Name=vpc-id,Values="$vpc" Name=default-for-az,Values=true \
              Name=map-public-ip-on-launch,Values=true --output text \
              --query 'Subnets[].[SubnetId,AvailabilityZone,AvailabilityZoneId]')
  local offered; offered=$(a ec2 describe-instance-type-offerings --location-type availability-zone \
              --filters Name=instance-type,Values="$NODE_TYPE" --output text --query 'InstanceTypeOfferings[].Location' | tr '\t\n' '  ')
  subnets=$(printf '%s\n' "$subnets" | awk -v off=" $offered " '$3 != "use1-az3" && index(off, " "$2" ") {print $1}' \
            | sort | head -2 | paste -sd, -)
  [ "$(tr ',' '\n' <<<"$subnets" | grep -c .)" = 2 ] || die "need 2 default public subnets in zones offering $NODE_TYPE, got '$subnets'"
  step "default VPC $vpc, subnets $subnets"
  ensure_role "$CROLE" eks.amazonaws.com '' AmazonEKSClusterPolicy
  ensure_role "$NROLE" ec2.amazonaws.com '' AmazonEKSWorkerNodePolicy AmazonEKS_CNI_Policy AmazonEC2ContainerRegistryReadOnly
  if ! out=$(a ec2 describe-launch-templates --launch-template-names "$LT" 2>&1); then
    missing "$out" || die "describe-launch-templates: $out"
    local tg='[{"Key":"Owner","Value":"'"$TRAINEE"'"},{"Key":"Purpose","Value":"'"$PURPOSE"'"},{"Key":"tw-poc","Value":"'"$TW_POC"'"}]'
    a ec2 create-launch-template --launch-template-name "$LT" \
      --tag-specifications '[{"ResourceType":"launch-template","Tags":'"$tg"'}]' \
      --launch-template-data '{"BlockDeviceMappings":[{"DeviceName":"/dev/xvda","Ebs":{"VolumeSize":20,"VolumeType":"gp3","DeleteOnTermination":true}}],
        "MetadataOptions":{"HttpTokens":"required","HttpPutResponseHopLimit":2},
        "TagSpecifications":[{"ResourceType":"instance","Tags":'"$tg"'},{"ResourceType":"volume","Tags":'"$tg"'},
                             {"ResourceType":"network-interface","Tags":'"$tg"'}]}' >/dev/null
    step "created launch template $LT"
  fi
  out=$(cluster_owner) || true
  if missing "$out"; then
    a eks create-cluster --name "$CLUSTER" --kubernetes-version "$K8S_VERSION" \
      --role-arn "arn:aws:iam::$acct:role/$CROLE" \
      --resources-vpc-config "subnetIds=$subnets,endpointPublicAccess=true,endpointPrivateAccess=false" \
      --access-config authenticationMode=API,bootstrapClusterCreatorAdminPermissions=true \
      --upgrade-policy supportType=STANDARD --tags "$TAGS_KV" >/dev/null
    step "create-cluster $CLUSTER sent"
  elif [ "$out" != "$TRAINEE" ]; then die "cluster $CLUSTER exists with Owner '$out': not ours, stopping"; fi
  a eks wait cluster-active --name "$CLUSTER"; step "cluster $CLUSTER ACTIVE"
  if out=$(a eks describe-nodegroup --cluster-name "$CLUSTER" --nodegroup-name "$NG" 2>&1); then :; else
    missing "$out" || die "describe-nodegroup: $out"
    a eks create-nodegroup --cluster-name "$CLUSTER" --nodegroup-name "$NG" --node-role "arn:aws:iam::$acct:role/$NROLE" \
      --subnets $(tr ',' ' ' <<<"$subnets") --instance-types "$NODE_TYPE" --ami-type "$AMI_TYPE" \
      --launch-template "name=$LT" --scaling-config minSize=1,maxSize=1,desiredSize=1 --capacity-type ON_DEMAND \
      --tags "$TAGS_KV" >/dev/null
    step "create-nodegroup $NG sent"
  fi
  a eks wait nodegroup-active --cluster-name "$CLUSTER" --nodegroup-name "$NG"; step "node group $NG ACTIVE"
  nodes
}

nodes() {
  command -v "$KUBECTL" >/dev/null || die "kubectl not found: run scripts/mm/fetch-kubectl.sh"
  mkdir -p "$STATE"; chmod 0700 "$STATE"
  a eks update-kubeconfig --name "$CLUSTER" --kubeconfig "$KCFG" >/dev/null
  KUBECONFIG="$KCFG" "$KUBECTL" get nodes -o wide
}

down() {
  local out p
  out=$(cluster_owner) || true
  if missing "$out"; then step "no cluster $CLUSTER"
  elif [ "$out" != "$TRAINEE" ]; then die "cluster $CLUSTER has Owner '$out': not ours, not deleting"
  else
    if a eks describe-nodegroup --cluster-name "$CLUSTER" --nodegroup-name "$NG" >/dev/null 2>&1; then
      a eks delete-nodegroup --cluster-name "$CLUSTER" --nodegroup-name "$NG" >/dev/null 2>&1 || true
      a eks wait nodegroup-deleted --cluster-name "$CLUSTER" --nodegroup-name "$NG"; step "node group $NG deleted"
    fi
    # Do not swallow delete-cluster errors (2026-12-04 real run: the error was hidden and the waiter then failed on
    # "ACTIVE"). Right after a node group is deleted EKS may still answer ResourceInUseException: retry that briefly.
    local i
    for i in 1 2 3 4 5 6 7 8 9 10; do
      if out=$(a eks delete-cluster --name "$CLUSTER" 2>&1 >/dev/null); then break; fi
      missing "$out" && break
      grep -q ResourceInUseException <<<"$out" && [ "$i" -lt 10 ] || die "delete-cluster $CLUSTER: $out"
      step "delete-cluster not accepted yet ($(head -1 <<<"$out")), retry $i in 30 s"; sleep 30
    done
    a eks wait cluster-deleted --name "$CLUSTER"; step "cluster $CLUSTER deleted"
  fi
  if out=$(a ec2 describe-launch-templates --launch-template-names "$LT" --output text \
             --query "LaunchTemplates[0].Tags[?Key=='Owner'].Value" 2>&1); then
    [ "$out" = "$TRAINEE" ] || die "launch template $LT has Owner '$out': not ours, not deleting"
    a ec2 delete-launch-template --launch-template-name "$LT" >/dev/null; step "launch template $LT deleted"
  else missing "$out" || die "describe-launch-templates: $out"; fi
  local r
  for r in "$NROLE" "$CROLE"; do
    if ! out=$(aws iam get-role --role-name "$r" 2>&1); then missing "$out" || die "get-role $r: $out"; continue; fi
    [ "$(role_owner "$r")" = "$TRAINEE" ] || die "IAM role $r has no Owner=$TRAINEE: not ours, not deleting"
    for p in $(aws iam list-attached-role-policies --role-name "$r" --output text --query 'AttachedPolicies[].PolicyArn'); do
      aws iam detach-role-policy --role-name "$r" --policy-arn "$p"
    done
    for p in $(aws iam list-instance-profiles-for-role --role-name "$r" --output text --query 'InstanceProfiles[].InstanceProfileName'); do
      aws iam remove-role-from-instance-profile --instance-profile-name "$p" --role-name "$r"   # EKS normally removes it first
    done
    aws iam delete-role --role-name "$r"; step "IAM role $r deleted"
  done
  rm -f "$KCFG"; rmdir "$STATE" 2>/dev/null || true
  step "down finished: run scripts/aws/verify-empty.sh"
}

case "${1:-}" in up) up ;; nodes) nodes ;; down) down ;; *) echo "usage: $0 up|nodes|down"; exit 2 ;; esac
