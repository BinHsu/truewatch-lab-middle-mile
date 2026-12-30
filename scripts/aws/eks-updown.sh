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
#
# CHAPTER=12 (one cluster <prefix>c12, kept for chapters 12-15 and deleted at the end of chapter 15) adds, on top of
# the chapter-11 pieces (same names with c12): 2 x t4g.medium nodes instead of 1 x t4g.small (the whole week-2
# stack plus the EBS CSI pods does not fit 2 GiB / 11 pods; two nodes let chapter 14 put the probe on the other node);
# IAM role <prefix>c12-ebs-csi-role (trust pods.eks.amazonaws.com, AWS managed AmazonEBSCSIDriverPolicy) handed to
# the EBS CSI controller through EKS Pod Identity (no OIDC provider); EKS add-ons eks-pod-identity-agent and
# aws-ebs-csi-driver; four ECR repositories <prefix>c12-{flowports,nfs,probe,app-java} for the images built on the
# laptop (nodes cannot pull a laptop's local images). down for chapter 12 first removes what lives inside the cluster
# (scripts/aws/eks-stack.sh down: the namespace, so the CSI driver deletes the Kafka volume while it still runs) and
# the chapter-14 flow logs, then deletes as for chapter 11, then any EBS volume still tagged Owner=$TRAINEE and
# Purpose=$PURPOSE and tw-poc=$TW_POC that is "available" (the usual leftover; not the volume of a week-4 cluster), and the ECR repositories with their images.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
KUBECTL="${KUBECTL:-$( [ -x "$ROOT/.tools/bin/kubectl" ] && echo "$ROOT/.tools/bin/kubectl" || echo kubectl)}"
K8S_VERSION="${K8S_VERSION:-1.35}"             # EKS standard support until 2027-03-27
CH="${CHAPTER:-11}"
case "$CH" in 11|12) ;; *) echo "FAIL CHAPTER must be 11 or 12 (chapters 13-15 reuse the chapter-12 cluster), got '$CH'"; exit 2 ;; esac
if [ "$CH" = 11 ]; then NODE_TYPE="${NODE_TYPE:-t4g.small}"; NODES="${NODES:-1}"
else NODE_TYPE="${NODE_TYPE:-t4g.medium}"; NODES="${NODES:-2}"; fi
AMI_TYPE="${AMI_TYPE:-AL2023_ARM_64_STANDARD}"
AWS_CLI_PIN="${AWS_CLI_PIN:-2.37.5}"
CLUSTER="${AWS_PREFIX}c$CH"; NG="${CLUSTER}-ng1"; LT="${CLUSTER}-lt"
CROLE="${CLUSTER}-cluster-role"; NROLE="${CLUSTER}-node-role"; EROLE="${CLUSTER}-ebs-csi-role"
REPOS=(flowports nfs probe app-java)           # chapter 12: ECR repositories <cluster>-<name>
STATE="${AWS_STATE:-$ROOT/.tools/run/aws-$TRAINEE}"; KCFG="$STATE/kubeconfig"
TAGS_KV="Owner=$TRAINEE,Purpose=$PURPOSE,tw-poc=$TW_POC"
TAGS_IAM=(Key=Owner,Value="$TRAINEE" Key=Purpose,Value="$PURPOSE" Key=tw-poc,Value="$TW_POC")
a() { aws --region "$AWS_REGION" "$@"; }
t0=$(date +%s); step() { echo "INFO [$(( $(date +%s) - t0 )) s] $*"; }
die() { echo "FAIL $*"; exit 1; }
missing() { grep -qE 'NotFound|NoSuchEntity|does not exist|InvalidLaunchTemplateName|RepositoryNotFound' <<<"$1"; }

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
      --description "course chapter $CH, $TW_POC" --tags "${TAGS_IAM[@]}" >/dev/null
    step "created IAM role $name"
  fi
  local p; for p in "$@"; do aws iam attach-role-policy --role-name "$name" --policy-arn "arn:aws:iam::aws:policy/$p" >/dev/null; done
}
cluster_owner() { a eks describe-cluster --name "$CLUSTER" --output text --query 'cluster.tags.Owner' 2>&1; }

# chapter 12: ECR repositories (one per image), and two add-ons once the nodes run
repo_owner() {
  local arn
  arn=$(a ecr describe-repositories --repository-names "$1" --output text --query 'repositories[0].repositoryArn' 2>/dev/null) || return 0
  a ecr list-tags-for-resource --resource-arn "$arn" --output text --query "tags[?Key=='Owner'].Value" 2>/dev/null || true
}
ensure_repos() {
  local r out
  for r in "${REPOS[@]}"; do
    if out=$(a ecr describe-repositories --repository-names "$CLUSTER-$r" 2>&1); then
      [ "$(repo_owner "$CLUSTER-$r")" = "$TRAINEE" ] || die "ECR repository $CLUSTER-$r exists without Owner=$TRAINEE: not ours, stopping"
    else
      missing "$out" || die "describe-repositories $CLUSTER-$r: $out"
      a ecr create-repository --repository-name "$CLUSTER-$r" --image-tag-mutability MUTABLE \
        --image-scanning-configuration scanOnPush=false --tags "${TAGS_IAM[@]}" >/dev/null
      step "created ECR repository $CLUSTER-$r"
    fi
  done
}
ensure_addon() {  # name [pod-identity-association]
  local out
  if ! out=$(a eks describe-addon --cluster-name "$CLUSTER" --addon-name "$1" 2>&1); then
    missing "$out" || die "describe-addon $1: $out"
    a eks create-addon --cluster-name "$CLUSTER" --addon-name "$1" --tags "$TAGS_KV" \
      ${2:+--pod-identity-associations "$2"} >/dev/null
    step "create-addon $1 sent"
  fi
  a eks wait addon-active --cluster-name "$CLUSTER" --addon-name "$1"; step "add-on $1 ACTIVE"
}

up() {
  local vpc subnets out
  # before anything is paid for: chapter 12 needs images that only an arm64 computer builds, every chapter needs kubectl
  if [ "$CH" = 12 ]; then source "$ROOT/scripts/arch.sh"; need_arm64 "chapter 12"; fi
  command -v "$KUBECTL" >/dev/null || die "kubectl not found: run scripts/mm/fetch-kubectl.sh"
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
  if [ "$CH" = 12 ]; then
    ensure_role "$EROLE" pods.eks.amazonaws.com ',"sts:TagSession"' service-role/AmazonEBSCSIDriverPolicy
    ensure_repos
  fi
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
      --launch-template "name=$LT" --scaling-config "minSize=$NODES,maxSize=$NODES,desiredSize=$NODES" --capacity-type ON_DEMAND \
      --tags "$TAGS_KV" >/dev/null
    step "create-nodegroup $NG sent"
  fi
  a eks wait nodegroup-active --cluster-name "$CLUSTER" --nodegroup-name "$NG"; step "node group $NG ACTIVE"
  if [ "$CH" = 12 ]; then
    ensure_addon eks-pod-identity-agent
    ensure_addon aws-ebs-csi-driver "serviceAccount=ebs-csi-controller-sa,roleArn=arn:aws:iam::$acct:role/$EROLE"
  fi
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
  if [ "$CH" = 12 ]; then
    # inside the cluster first: deleting the namespace lets the CSI driver delete the Kafka volume while it still runs
    if [ -f "$KCFG" ]; then
      bash "$ROOT/scripts/aws/eks-stack.sh" down || step "in-cluster cleanup did not finish; leftover volumes are deleted below"
    else step "no kubeconfig $KCFG: in-cluster cleanup skipped; leftover volumes are deleted below"; fi
    bash "$ROOT/scripts/aws/c14-flowlogs.sh" down || die "chapter-14 flow log cleanup failed"
  fi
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
  if [ "$CH" = 12 ]; then
    # EBS volumes the CSI driver made (StorageClass tags Owner/Purpose) and could not delete before the cluster went
    local vols v
    vols=$(a ec2 describe-volumes --filters "Name=tag:Owner,Values=$TRAINEE" "Name=tag:Purpose,Values=$PURPOSE" "Name=tag:tw-poc,Values=$TW_POC" \
             Name=status,Values=available --output text --query 'Volumes[].VolumeId')
    while read -r v; do
      [ -n "$v" ] && [ "$v" != None ] || continue
      a ec2 delete-volume --volume-id "$v" >/dev/null; step "leftover EBS volume $v deleted"
    done < <(tr '\t' '\n' <<<"$vols")
    for p in "${REPOS[@]}"; do
      if ! out=$(a ecr describe-repositories --repository-names "$CLUSTER-$p" 2>&1); then
        missing "$out" || die "describe-repositories $CLUSTER-$p: $out"; continue
      fi
      [ "$(repo_owner "$CLUSTER-$p")" = "$TRAINEE" ] || die "ECR repository $CLUSTER-$p has no Owner=$TRAINEE: not ours, not deleting"
      a ecr delete-repository --repository-name "$CLUSTER-$p" --force >/dev/null; step "ECR repository $CLUSTER-$p deleted with its images"
    done
  fi
  if out=$(a ec2 describe-launch-templates --launch-template-names "$LT" --output text \
             --query "LaunchTemplates[0].Tags[?Key=='Owner'].Value" 2>&1); then
    [ "$out" = "$TRAINEE" ] || die "launch template $LT has Owner '$out': not ours, not deleting"
    a ec2 delete-launch-template --launch-template-name "$LT" >/dev/null; step "launch template $LT deleted"
  else missing "$out" || die "describe-launch-templates: $out"; fi
  local r roles=("$NROLE" "$CROLE")
  [ "$CH" = 12 ] && roles=("$EROLE" "${roles[@]}")
  for r in "${roles[@]}"; do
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
