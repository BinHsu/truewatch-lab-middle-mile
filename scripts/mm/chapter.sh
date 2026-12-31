#!/usr/bin/env bash
# Bring up week-2 chapter N (6-10) for one trainee: apply k8s/chapters/ch06, then ch07, ... up to chNN, each on top
# of the one before, building each local image just before the chapter that first needs it.
#   TRAINEE=<name> scripts/mm/chapter.sh N [--with-truewatch]
# Chapter checks: check-clean.sh before, CHAPTER=N load-ramp.sh after (chapter 10 also broker-drill.sh), then
# teardown.sh and verify-empty.sh. --with-truewatch adds the TrueWatch destination from .env (chapter 7 on).
set -euo pipefail
source "$(dirname "$0")/lib.sh"
source "$ROOT/scripts/arch.sh"; need_arm64 "chapters 6-10"
N="${1:-}"; case "$N" in 6|7|8|9|10) ;; *) echo "FAIL usage: chapter.sh 6|7|8|9|10 [--with-truewatch]"; exit 2 ;; esac
TW="${2:-}"
need_cluster
build() { docker build -q --label "Owner=$TRAINEE" --label "Purpose=$PURPOSE" -t "$1" -f "$2" "$3" >/dev/null && pass "image $1"; }
apply_ch() { render "$ROOT/k8s/chapters/ch$(printf %02d "$1")" | k apply -f - >/dev/null && pass "applied k8s/chapters/ch$(printf %02d "$1") as $NS"; }
for c in $(seq 6 "$N"); do
  echo "--- chapter $c"
  case $c in
    6) apply_ch 6
       k -n "$NS" rollout status statefulset/kafka --timeout=300s >/dev/null && pass "kafka ready"
       k -n "$NS" wait --for=condition=complete job/kafka-init --timeout=180s >/dev/null && pass "topic lab-events created" ;;
    7) [ -x "$ROOT/vendor/flowports/collectway" ] || { echo "FAIL vendor/flowports missing: run scripts/fetch-vendor.sh"; exit 1; }
       B="$ROOT/.tools/build"; rm -rf "$B"; mkdir -p "$B/probe"
       cp "$ROOT/scripts/probe.py" "$ROOT/scripts/mm/ramp-gen.py" "$ROOT/scripts/mm/http-ramp-gen.py" "$B/probe/"
       build "${PREFIX}flowports:0.5.6" "$ROOT/k8s/images/flowports/Dockerfile" "$ROOT/vendor/flowports"
       build "${PREFIX}probe:local"     "$ROOT/k8s/images/probe/Dockerfile"     "$B/probe"
       rm -rf "$B"
       apply_ch 7
       k -n "$NS" rollout status deploy/flowports --timeout=120s >/dev/null && pass "flowports ready"
       # FlowPorts setup: destinations, the four flows, publish, start; then the Secret fp-tokens for chapters 8-9
       pf_start
       if [ "$TW" = "--with-truewatch" ]; then python3 "$ROOT/scripts/mm/fp-setup.py"; else python3 "$ROOT/scripts/mm/fp-setup.py" --kafka-only; fi
       pf_stop ;;
    8) [ -f "$ROOT/app/java/lib/beacon-javaagent-1.3.4.jar" ] || { echo "FAIL Beacon agent missing: run scripts/fetch-vendor.sh"; exit 1; }
       build "${PREFIX}app-java:local" "$ROOT/app/java/Dockerfile" "$ROOT/app/java"
       apply_ch 8
       k -n "$NS" rollout status daemonset/datakit --timeout=900s >/dev/null && pass "datakit ready"
       k -n "$NS" rollout status deploy/app --timeout=300s >/dev/null && pass "app ready" ;;
    9) [ -x "$ROOT/vendor/netflowscout/bin/netflowscout" ] || { echo "FAIL vendor/netflowscout missing: run scripts/fetch-vendor.sh netflowscout"; exit 1; }
       B="$ROOT/.tools/build"; rm -rf "$B"; mkdir -p "$B/nfs"
       cp -R "$ROOT/vendor/netflowscout" "$B/nfs/nfs"; cp -R "$ROOT/netflowscout" "$B/nfs/cfg"
       build "${PREFIX}nfs:0.3.0-dev" "$ROOT/k8s/images/nfs/Dockerfile" "$B/nfs"
       rm -rf "$B"
       apply_ch 9
       k -n "$NS" rollout status deploy/app --timeout=300s >/dev/null && pass "app + netflowscout ready" ;;
    10) apply_ch 10   # no new objects: the same stack as chapter 9; the chapter is the load ramp and the drill
       k -n "$NS" rollout status deploy/app --timeout=300s >/dev/null && pass "whole stack ready (no new objects in chapter 10)" ;;
  esac
done
echo "RESULT PASS chapter $N up in $NS"
