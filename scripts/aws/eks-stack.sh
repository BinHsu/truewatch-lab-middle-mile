#!/usr/bin/env bash
# Chapters 12-15 inside the EKS cluster tw-mile-<trainee>-c12 (made by `CHAPTER=12 scripts/aws/eks-updown.sh up`).
# The AWS layer stays in eks-updown.sh; this script is the in-cluster part plus the image push, and reuses the week-2
# scripts with MM_TARGET=eks (scripts/mm/lib.sh), so the checks print the same PASS/FAIL/RESULT lines as week 2.
#   TRAINEE=<you> AWS_PROFILE=<p> AWS_REGION=<r> scripts/aws/eks-stack.sh images        # build arm64 images, push to ECR
#   TRAINEE=<you> scripts/aws/eks-stack.sh up                   # chapter 12: overlay k8s/overlays/eks, FlowPorts -> Kafka
#   TRAINEE=<you> TW_ENV_FILE=<path> [TW_TOKEN_VAR=<name>] scripts/aws/eks-stack.sh up --with-truewatch   # chapter 13
#   TRAINEE=<you> scripts/aws/eks-stack.sh probe <marker>       # chapters 12-14: story probe + three-way join in Kafka
#   TRAINEE=<you> [CHAPTER=7|8|9] scripts/aws/eks-stack.sh ramp [rates...]   # chapter 15: load-ramp + cost + latency
#   TRAINEE=<you> scripts/aws/eks-stack.sh down                 # namespace + StorageClass; waits until the volume is gone
# images: the laptop's docker (colima profile mm-local, arm64) builds the four lab images for linux/arm64 and pushes
# them to the ECR repositories tw-mile-<you>-c12-{flowports,nfs,probe,app-java}. The ECR login lives in a private
# docker config under .tools/run/aws-<you>/docker that is deleted when the script ends; ~/.docker is not touched.
# The registry host (<account>.dkr.ecr.<region>.amazonaws.com) is written to .tools/run/aws-<you>/registry (git-ignored).
set -uo pipefail
export MM_TARGET=eks
source "$(dirname "$0")/../mm/lib.sh"
AWS_REGION="${AWS_REGION:-us-east-1}"; export AWS_PAGER=""
CLUSTER="tw-mile-$TRAINEE-c$EKS_CH"   # EKS_CH from scripts/mm/lib.sh: 12 (week 3) or 17 (week 4)
mkdir -p "$AWS_RUN"; chmod 0700 "$AWS_RUN"

images() {
  source "$ROOT/scripts/arch.sh"; need_arm64 "building the lab images (chapters 12-15 and 17-20)"
  local acct reg dcfg arch B
  command -v docker >/dev/null || { echo "FAIL docker CLI not found"; exit 1; }
  docker info >/dev/null 2>&1 || { echo "FAIL docker daemon of profile $PROFILE not reachable at $DOCKER_HOST: run scripts/mm/cluster-up.sh"; exit 1; }
  arch=$(docker info --format '{{.Architecture}}')
  case "$arch" in aarch64|arm64) pass "docker daemon is $arch (the nodes are arm64 Graviton)" ;;
    *) fail "docker daemon is $arch, not arm64: the vendor binaries are pinned for arm64 only (docs/gap-list.md row 6)"; result images ;; esac
  [ -x "$ROOT/vendor/flowports/collectway" ] && [ -x "$ROOT/vendor/netflowscout/bin/netflowscout" ] && [ -f "$ROOT/app/java/lib/beacon-javaagent-1.3.4.jar" ] \
    || { echo "FAIL vendor pieces missing: run scripts/fetch-vendor.sh"; exit 1; }
  acct=$(aws --region "$AWS_REGION" sts get-caller-identity --output text --query Account) || { echo "FAIL AWS credentials do not answer"; exit 1; }
  [ -z "${EXPECT_ACCOUNT:-}" ] || [ "$acct" = "$EXPECT_ACCOUNT" ] || { echo "FAIL account is not EXPECT_ACCOUNT"; exit 1; }
  reg="$acct.dkr.ecr.$AWS_REGION.amazonaws.com"
  local r; for r in flowports nfs probe app-java; do
    aws --region "$AWS_REGION" ecr describe-repositories --repository-names "$CLUSTER-$r" >/dev/null 2>&1 \
      || { echo "FAIL ECR repository $CLUSTER-$r missing: run CHAPTER=12 scripts/aws/eks-updown.sh up"; exit 1; }
  done
  dcfg="$AWS_RUN/docker"; mkdir -p "$dcfg"; chmod 0700 "$dcfg"
  trap 'rm -rf "$dcfg" "$ROOT/.tools/build"' EXIT
  aws --region "$AWS_REGION" ecr get-login-password | docker --config "$dcfg" login --username AWS --password-stdin "$reg" >/dev/null \
    || { echo "FAIL docker login to the account's ECR"; exit 1; }
  pass "logged in to the account's ECR (private docker config, removed at exit)"
  B="$ROOT/.tools/build"; rm -rf "$B"; mkdir -p "$B/nfs" "$B/probe"
  cp -R "$ROOT/vendor/netflowscout" "$B/nfs/nfs"; cp -R "$ROOT/netflowscout" "$B/nfs/cfg"
  cp "$ROOT/scripts/probe.py" "$ROOT/scripts/mm/ramp-gen.py" "$ROOT/scripts/mm/http-ramp-gen.py" "$B/probe/"
  push() {  # name tag dockerfile context
    local ref="$reg/$CLUSTER-$1:$2"
    docker --config "$dcfg" build -q --platform linux/arm64 --label "Owner=$TRAINEE" --label "Purpose=$PURPOSE" -t "$ref" -f "$3" "$4" >/dev/null \
      && docker --config "$dcfg" push -q "$ref" >/dev/null && docker image rm "$ref" >/dev/null && pass "image $CLUSTER-$1:$2 pushed" \
      || fail "image $CLUSTER-$1:$2 not pushed"
  }
  # FlowPorts runs on a bare ubuntu image with no CA store. compose mounts certs/ca-bundle.pem and sets SSL_CERT_FILE;
  # the cluster has no such mount, so the bundle is baked into the ECR image instead (real run 2026-12-04: every
  # batch to the TrueWatch destination failed with code tls_error "Destination TLS handshake or certificate
  # validation failed"). The bundle is public CA certificates only: certs/ca-bundle.pem if present, else the laptop's.
  local ca; for ca in "$ROOT/certs/ca-bundle.pem" /etc/ssl/cert.pem /etc/ssl/certs/ca-certificates.crt; do [ -s "$ca" ] && break; done
  [ -s "$ca" ] || { echo "FAIL no CA bundle for the FlowPorts image: see certs/README.md"; exit 1; }
  cp -R "$ROOT/vendor/flowports" "$B/fp"; cp "$ca" "$B/fp/ca-bundle.pem"
  { cat "$ROOT/k8s/images/flowports/Dockerfile"
    echo 'COPY ca-bundle.pem /etc/ssl/certs/ca-certificates.crt'
    echo 'ENV SSL_CERT_FILE=/etc/ssl/certs/ca-certificates.crt'; } > "$B/fp.Dockerfile"
  push flowports 0.5.6     "$B/fp.Dockerfile"                      "$B/fp"
  push nfs       0.3.0-dev "$ROOT/k8s/images/nfs/Dockerfile"       "$B/nfs"
  push probe     local     "$ROOT/k8s/images/probe/Dockerfile"     "$B/probe"
  push app-java  local     "$ROOT/app/java/Dockerfile"             "$ROOT/app/java"
  printf '%s\n' "$reg" > "$AWS_RUN/registry"; chmod 0600 "$AWS_RUN/registry"
  result "images pushed to ECR $CLUSTER-*"
}

up() {
  need_cluster
  REGISTRY="$(cat "$AWS_RUN/registry" 2>/dev/null || true)"
  local y; y=$(render) || { echo "FAIL render k8s/overlays/eks"; exit 1; }
  grep -q 'registry\.invalid' <<<"$y" && { echo "FAIL registry placeholder left in the rendered overlay"; exit 1; }
  # Pin each ECR image to the digest that is in ECR now. The tags are reused (0.5.6, local) and the pods pull with
  # IfNotPresent, so after a re-push a node would keep running the image it cached first (real run 2026-12-04).
  local ref repo tag dg
  for ref in $(grep -oE "$REGISTRY/$CLUSTER-[a-z-]+:[A-Za-z0-9._-]+" <<<"$y" | sort -u); do
    repo=${ref#"$REGISTRY/"}; tag=${repo##*:}; repo=${repo%:*}
    dg=$(aws --region "$AWS_REGION" ecr describe-images --repository-name "$repo" --image-ids imageTag="$tag" \
           --output text --query 'imageDetails[0].imageDigest') || { echo "FAIL image $repo:$tag not in ECR: run images"; exit 1; }
    y=$(sed "s|$ref\$|$ref@$dg|" <<<"$y")
  done
  printf '%s\n' "$y" | k apply -f - >/dev/null && pass "applied k8s/overlays/eks as $NS" || { fail "apply"; result "up"; }
  k -n "$NS" rollout status statefulset/kafka --timeout=600s >/dev/null && pass "kafka ready (gp3 volume bound)" || fail "kafka not ready"
  k -n "$NS" wait --for=condition=complete job/kafka-init --timeout=300s >/dev/null && pass "topic lab-events created" || fail "topic job"
  k -n "$NS" rollout status deploy/flowports --timeout=300s >/dev/null && pass "flowports ready" || fail "flowports not ready"
  [ "$FAILS" = 0 ] || result "up $NS on $CTX"
  # Chapter 13 reconfigures a FlowPorts that chapter 12 already set up. FlowPorts 0.5.6 does not install an update of
  # a running socket flow (lab-cef stays partial_failure; real run 2026-12-04). Its state is an in-memory emptyDir, so
  # a restart gives a fresh, empty FlowPorts (the compose equivalent of up --force-recreate); the local state that
  # belonged to the old instance goes with it. DataKit and the app read the source tokens from the Secret fp-tokens
  # at start, so they are restarted after the new tokens are written.
  local fresh=0
  if [ -e "$STATE/admin.json" ]; then
    k -n "$NS" rollout restart deploy/flowports >/dev/null && k -n "$NS" rollout status deploy/flowports --timeout=300s >/dev/null \
      && pass "flowports restarted empty (it was configured before)" || { fail "flowports restart"; result "up"; }
    rm -rf "$STATE"; fresh=1
  fi
  pf_start || result "up"
  if [ "${1:-}" = "--with-truewatch" ]; then
    [ -n "${TW_ENV_FILE:-}" ] || { fail "--with-truewatch needs TW_ENV_FILE=<env file with DATAWAY_URL and the token>"; result up; }
    python3 "$ROOT/scripts/mm/fp-setup.py" || fail "FlowPorts setup with the TrueWatch destination"
  else python3 "$ROOT/scripts/mm/fp-setup.py" --kafka-only || fail "FlowPorts setup"; fi
  pf_stop
  if [ "$fresh" = 1 ]; then
    # The app pod is deleted, not rolled: a rolling restart needs room for a second app pod (1.5 GiB of limits) next
    # to the old one, and 2 x t4g.medium have none (real run 2026-12-04: the new pod stayed Pending, Insufficient
    # memory). Deleting the pod keeps the template; its ReplicaSet starts one again once the old one is gone.
    k -n "$NS" rollout restart daemonset/datakit >/dev/null && k -n "$NS" delete pod -l app.kubernetes.io/name=app --wait=false >/dev/null \
      && pass "datakit and app restarted with the new source tokens" || fail "restart datakit/app"
  fi
  k -n "$NS" rollout status daemonset/datakit --timeout=900s >/dev/null && pass "datakit ready on every node" || fail "datakit not ready"
  k -n "$NS" rollout status deploy/app --timeout=600s >/dev/null && pass "app + netflowscout ready" || fail "app not ready"
  local v; v=$(k get pv -o jsonpath='{range .items[*]}{.spec.claimRef.namespace} {.spec.csi.volumeHandle}{"\n"}{end}' | awk -v ns="$NS" '$1 == ns {print $2}')
  [ -n "$v" ] && info_line "Kafka volume $v (EBS, tagged Owner=$TRAINEE): deleted by 'down' through the CSI driver"
  result "up $NS on $CTX"
}
info_line() { echo "INFO $*"; }

down() {
  need_cluster
  k delete namespace "$NS" --ignore-not-found --wait=true --timeout=600s >/dev/null && pass "namespace $NS deleted" || fail "namespace $NS not deleted"
  k delete storageclass "$NS-gp3" --ignore-not-found >/dev/null && pass "StorageClass $NS-gp3 deleted" || fail "StorageClass $NS-gp3"
  local left=""
  for _ in $(seq 60); do   # the CSI driver deletes the EBS volume (reclaim Delete) after the claim goes
    left=$(k get pv -o jsonpath='{range .items[*]}{.metadata.name} {.spec.claimRef.namespace}{"\n"}{end}' | awk -v ns="$NS" '$2 == ns {print $1}')
    [ -z "$left" ] && break; sleep 5
  done
  if [ -n "$left" ]; then fail "PVs of $NS still there after 300 s: $(echo $left)"; else pass "no PV of $NS left (the EBS volume is deleted)"; fi
  rm -rf "$STATE"
  if [ "$FAILS" = 0 ]; then echo "RESULT DONE in-cluster teardown $NS (cluster: CHAPTER=12 scripts/aws/eks-updown.sh down)"; else echo "RESULT FAIL in-cluster teardown $NS ($FAILS)"; exit 1; fi
}

case "${1:-}" in
  images) images ;;
  up) up "${2:-}" ;;
  probe) shift; exec bash "$ROOT/scripts/mm/probe.sh" "$@" ;;
  ramp) shift
    # cost per hour of everything the chapter-12 cluster runs (list prices, see scripts/aws/cost.py), for the cost line
    COST_PER_HOUR=$(python3 -I "$ROOT/scripts/aws/cost.py" --per-hour) || exit 1
    export COST_PER_HOUR LATENCY=1
    python3 -I "$ROOT/scripts/aws/cost.py"
    exec bash "$ROOT/scripts/mm/load-ramp.sh" "$@" ;;
  down) down ;;
  *) echo "usage: $0 images|up [--with-truewatch]|probe <marker>|ramp [rates...]|down"; exit 2 ;;
esac
