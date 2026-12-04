#!/usr/bin/env bash
# Chapter 11: create the cluster of k8s/eks/ch11-cluster.yaml, show its node, or delete it; prints how long each took
# (chapter 11 records create and delete time instead of a load ramp).
#   TRAINEE=<name> AWS_PROFILE=<profile> scripts/aws/eks-updown.sh up      # create, then kubectl get nodes
#   TRAINEE=<name> AWS_PROFILE=<profile> scripts/aws/eks-updown.sh nodes   # kubectl get nodes again
#   TRAINEE=<name> AWS_PROFILE=<profile> scripts/aws/eks-updown.sh down    # delete and wait
# The kubeconfig goes to .tools/run/<trainee>/kubeconfig (git-ignored); ~/.kube/config is not touched.
# Needs .tools/bin/eksctl (scripts/aws/fetch-eksctl.sh) and .tools/bin/kubectl (scripts/mm/fetch-kubectl.sh).
set -euo pipefail
source "$(dirname "$0")/lib.sh"
export PATH="$ROOT/.tools/bin:$PATH"
STATE="$ROOT/.tools/run/$TRAINEE"
CFG="$STATE/ch11-cluster.yaml"
KCFG="$STATE/kubeconfig"
mkdir -p "$STATE"; chmod 0700 "$STATE"
sed -e "s/tw-mile-t01-/$AWS_PREFIX/" -e "s/Owner: t01\$/Owner: $TRAINEE/" -e "s/region: us-east-1\$/region: $AWS_REGION/" \
  "$ROOT/k8s/eks/ch11-cluster.yaml" >"$CFG"
[ "$AWS_REGION" = us-east-1 ] || { echo "FAIL ch11-cluster.yaml pins zones us-east-1a/b; edit availabilityZones for $AWS_REGION"; exit 1; }
for t in eksctl kubectl; do command -v $t >/dev/null || { echo "FAIL $t not in .tools/bin"; exit 1; }; done
t0=$(date +%s)
case "${1:-}" in
  up)
    eksctl create cluster -f "$CFG" --kubeconfig "$KCFG"
    echo "INFO create took $(( $(date +%s) - t0 )) s"
    KUBECONFIG="$KCFG" kubectl get nodes -o wide ;;
  nodes) KUBECONFIG="$KCFG" kubectl get nodes -o wide ;;
  down)
    eksctl delete cluster -f "$CFG" --wait --disable-nodegroup-eviction
    echo "INFO delete took $(( $(date +%s) - t0 )) s"
    rm -f "$KCFG" "$CFG"; rmdir "$STATE" 2>/dev/null || true ;;
  *) echo "usage: $0 up|nodes|down"; exit 2 ;;
esac
