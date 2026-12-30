#!/usr/bin/env bash
# Build the local images, apply the overlay, configure FlowPorts (Kafka destination only by default) and wait until
# every workload is ready.   TRAINEE=<name> scripts/mm/up.sh [--with-truewatch]
# --with-truewatch also adds the TrueWatch destination from .env (DATAWAY_URL, DATAWAY_TOKEN); not run by default.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
source "$ROOT/scripts/arch.sh"; need_arm64 "the stack of chapters 6-10"
need_cluster
[ -x "$ROOT/vendor/flowports/collectway" ] && [ -x "$ROOT/vendor/netflowscout/bin/netflowscout" ] && [ -f "$ROOT/app/java/lib/beacon-javaagent-1.3.4.jar" ] \
  || { echo "FAIL vendor pieces missing: run scripts/fetch-vendor.sh"; exit 1; }
B="$ROOT/.tools/build"; rm -rf "$B"; mkdir -p "$B/nfs" "$B/probe"
cp -R "$ROOT/vendor/netflowscout" "$B/nfs/nfs"; cp -R "$ROOT/netflowscout" "$B/nfs/cfg"
cp "$ROOT/scripts/probe.py" "$ROOT/scripts/mm/ramp-gen.py" "$ROOT/scripts/mm/http-ramp-gen.py" "$B/probe/"
build() { docker build -q --label "Owner=$TRAINEE" --label "Purpose=$PURPOSE" -t "$1" -f "$2" "$3" >/dev/null && pass "image $1"; }
build "${PREFIX}flowports:0.5.6"    "$ROOT/k8s/images/flowports/Dockerfile" "$ROOT/vendor/flowports"
build "${PREFIX}nfs:0.3.0-dev"      "$ROOT/k8s/images/nfs/Dockerfile"       "$B/nfs"
build "${PREFIX}probe:local"        "$ROOT/k8s/images/probe/Dockerfile"     "$B/probe"
build "${PREFIX}app-java:local"     "$ROOT/app/java/Dockerfile"             "$ROOT/app/java"
rm -rf "$B"
render | k apply -f - >/dev/null && pass "applied k8s/overlays/local as $NS"
k -n "$NS" rollout status statefulset/kafka --timeout=300s >/dev/null && pass "kafka ready"
k -n "$NS" wait --for=condition=complete job/kafka-init --timeout=180s >/dev/null && pass "topic lab-events created"
k -n "$NS" rollout status deploy/flowports --timeout=120s >/dev/null && pass "flowports ready"
pf_start
if [ "${1:-}" = "--with-truewatch" ]; then python3 "$ROOT/scripts/mm/fp-setup.py"; else python3 "$ROOT/scripts/mm/fp-setup.py" --kafka-only; fi
k -n "$NS" rollout status daemonset/datakit --timeout=900s >/dev/null && pass "datakit ready"
k -n "$NS" rollout status deploy/app --timeout=300s >/dev/null && pass "app + netflowscout ready"
echo "RESULT PASS up $NS"
