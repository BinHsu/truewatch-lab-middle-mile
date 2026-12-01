#!/usr/bin/env bash
# Chapter 10 drill: delete the Kafka broker pod in the middle of a CEF ramp and let the StatefulSet bring it back.
# Passes when every line sent is in Kafka exactly once (no loss, no duplicate) and the topic's offsets stayed
# contiguous across the restart (the PVC kept the data).
#   TRAINEE=<name> [RATE=50] [SECS=60] [KILL_AT=15] scripts/mm/broker-drill.sh
set -uo pipefail
source "$(dirname "$0")/lib.sh"
need_cluster
RATE="${RATE:-50}"; SECS="${SECS:-60}"; KILL_AT="${KILL_AT:-15}"
pf_start || exit 1
s="drill-$(date -u +%H%M%S)"; run="ramp-$s"
e0=$(kafka_end); read -r f0 _ < <(python3 "$ROOT/scripts/mm/fp-sent.py")
uid0=$(k -n "$NS" get pod kafka-0 -o jsonpath='{.metadata.uid}')
job_apply ramp.yaml "STEP=$s" "RATE=$RATE" "SECONDS=$SECS" "RUN=$run"
echo "ramp $run: $RATE lines/s for ${SECS}s; deleting pod kafka-0 at +${KILL_AT}s"
sleep "$KILL_AT"
k -n "$NS" delete pod kafka-0 --wait=false >/dev/null && pass "pod kafka-0 deleted at +${KILL_AT}s (offset before the run: $e0)"
k -n "$NS" wait --for=condition=complete "job/ramp-$s" --timeout=$((SECS + 180))s >/dev/null || fail "drill job did not complete"
k -n "$NS" rollout status statefulset/kafka --timeout=300s >/dev/null
uid1=$(k -n "$NS" get pod kafka-0 -o jsonpath='{.metadata.uid}')
if [ -n "$uid1" ] && [ "$uid1" != "$uid0" ]; then pass "kafka-0 is a new pod and Ready"; else fail "kafka-0 was not replaced"; fi
sent=$(k -n "$NS" logs "job/ramp-$s" | sed -n 's/^SENT \([0-9]*\).*/\1/p')
# settle: Kafka branch pending 0 and the end offset unchanged for 5 s (FlowPorts retries while the broker is away)
last=-1
for _ in $(seq 60); do
  read -r f1 p1 < <(python3 "$ROOT/scripts/mm/fp-sent.py" 2>/dev/null || echo "x x"); e1=$(kafka_end)
  [ "$p1" = 0 ] && [ "$e1" = "$last" ] && break; last=$e1; sleep 5
done
d=$((e1 - e0))
dump="$STATE/drill-$s.txt"
k -n "$NS" exec kafka-0 -- /opt/kafka/bin/kafka-console-consumer.sh --bootstrap-server localhost:9092 --topic lab-events \
  --partition 0 --offset "$e0" --max-messages "$d" --timeout-ms 20000 --formatter-property print.offset=true >"$dump" 2>/dev/null || true
total=$(grep -o "\"$run-[0-9]*\"" "$dump" | wc -l | tr -d ' ')
uniq=$(grep -o "\"$run-[0-9]*\"" "$dump" | sort -u | wc -l | tr -d ' ')
read -r omin omax on < <(sed -n 's/^Offset:\([0-9]*\).*/\1/p' "$dump" | sort -n | awk 'NR==1{a=$1} {b=$1; n++} END {print a+0, b+0, n+0}')
echo "sent $sent, FlowPorts sent $((f1 - f0)), Kafka records of the run $total ($uniq distinct), topic offsets $omin-$omax ($on records read, delta $d)"
if [ -n "$sent" ] && [ "$uniq" = "$sent" ]; then pass "no loss: $uniq of $sent lines in Kafka"; else fail "loss: $uniq of ${sent:-?} lines in Kafka"; fi
if [ "$total" = "$uniq" ]; then pass "0 duplicates"; else fail "$((total - uniq)) duplicates"; fi
if [ "$on" = "$d" ] && [ "$on" -gt 0 ] && [ "$((omax - omin + 1))" = "$on" ] && [ "$omin" = "$e0" ]; then pass "offsets contiguous $omin-$omax across the restart"
else fail "offsets not contiguous: $omin-$omax, $on records, expected $d from $e0"; fi
result "broker-drill $RATE/s ${SECS}s, broker deleted at +${KILL_AT}s"
