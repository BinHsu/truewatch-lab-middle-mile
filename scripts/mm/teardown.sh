#!/usr/bin/env bash
# Delete everything of this trainee: namespace (with its PVCs), any labelled leftovers elsewhere, the images built
# for it and its local state. The colima profile itself stays; add --cluster to also stop it.
#   TRAINEE=<name> scripts/mm/teardown.sh [--cluster]      then run scripts/mm/verify-empty.sh
set -uo pipefail
source "$(dirname "$0")/lib.sh"
need_cluster
k delete namespace "$NS" --ignore-not-found --wait=true --timeout=300s && pass "namespace $NS deleted"
k delete pvc,all,cm,secret,job -A -l "Owner=$TRAINEE" --ignore-not-found --wait=true >/dev/null && pass "labelled leftovers deleted"
for _ in $(seq 60); do   # local-path removes the PV (reclaim Delete) shortly after its claim goes
  [ -z "$(k get pv -o jsonpath='{range .items[*]}{.spec.claimRef.namespace}{"\n"}{end}' | grep -x "$NS")" ] && break; sleep 2
done
ctrs=$(docker ps -aq --filter "label=io.kubernetes.pod.namespace=$NS")
if [ -n "$ctrs" ]; then docker rm -f $ctrs >/dev/null && pass "removed $(echo $ctrs | wc -w | tr -d ' ') leftover containers of $NS" || fail "containers of $NS not removed"; fi
imgs=$(docker images --format '{{.Repository}}:{{.Tag}}' | grep "^$PREFIX" || true)
if [ -n "$imgs" ]; then docker image rm $imgs >/dev/null && pass "images removed: $(echo $imgs)" || fail "images not removed: $(echo $imgs)"; fi
rm -rf "$STATE" && pass "local state .tools/run/$TRAINEE removed"
if [ "${1:-}" = "--cluster" ]; then colima stop -p "$PROFILE" && pass "colima profile $PROFILE stopped"; fi
if [ "$FAILS" = 0 ]; then echo "RESULT DONE teardown $TRAINEE (now run scripts/mm/verify-empty.sh)"; else echo "RESULT FAIL teardown $TRAINEE ($FAILS steps failed)"; exit 1; fi
