#!/usr/bin/env bash
# Story probe in the cluster, then the three-way join on the Kafka copy (scripts/join-kafka.py, unchanged).
#   TRAINEE=<name> scripts/mm/probe.sh [marker]     marker = two hex characters (default c1), new one per run
set -uo pipefail
source "$(dirname "$0")/lib.sh"
need_cluster
M="${1:-c1}"
case "$M" in [0-9a-f][0-9a-f]) ;; *) echo "FAIL marker must be two hex characters"; exit 2 ;; esac
mkdir -p "$STATE"; chmod 0700 "$STATE"
# margin: the app pod must have been Ready for 20 s. A probe started at once after rollout got 'connection refused'
# on its first request (probably the Service had no endpoint yet).
since=$(k -n "$NS" get pod -l app.kubernetes.io/name=app -o jsonpath='{.items[0].status.conditions[?(@.type=="Ready")].lastTransitionTime}')
age=$(( $(date -u +%s) - $(python3 -c "import datetime,sys;print(int(datetime.datetime.strptime(sys.argv[1],'%Y-%m-%dT%H:%M:%SZ').replace(tzinfo=datetime.timezone.utc).timestamp()))" "$since") ))
[ "$age" -lt 20 ] && { echo "app Ready for ${age}s, waiting $((20 - age))s"; sleep $((20 - age)); }
job_apply probe.yaml "MARKER=$M"
k -n "$NS" wait --for=condition=complete "job/probe-$M" --timeout=120s >/dev/null || { fail "probe job did not complete"; result probe; }
k -n "$NS" logs "job/probe-$M" > "$STATE/probe-$M.txt"
n=$(grep -c '"status": [0-9]' "$STATE/probe-$M.txt" || true)
if [ "$n" = 3 ]; then pass "probe-$M: 3 requests answered with an HTTP status, 3 CEF lines sent"; else fail "probe-$M: $n of 3 requests answered"; fi
echo "waiting 40 s for DataKit batches..."; sleep 40
kafka_dump "$STATE/kafka-dump.txt"
python3 "$ROOT/scripts/join-kafka.py" "$STATE/kafka-dump.txt" --trace-prefix "5eed$M" --cef-run "lab-$M" | tee "$STATE/join-$M.txt"
if grep -q '^3/3 requests' "$STATE/join-$M.txt" && [ "$(grep -c '^  device  offset' "$STATE/join-$M.txt")" = 3 ] \
   && [ "$(grep -c '^  span    offset' "$STATE/join-$M.txt")" = 3 ]; then
  pass "join 3/3: trace_id = IP + port on the wire, span found, device line found, per request"
else fail "join not 3/3 (see .tools/run/$TRAINEE/join-$M.txt)"; fi
result "probe $M"
