#!/usr/bin/env bash
# Step the CEF volume up and reconcile at every step: lines sent = FlowPorts sent to Kafka = Kafka records of the step.
#   TRAINEE=<name> scripts/mm/load-ramp.sh [rates...]     default 10 100 1000 lines/s, 10 s per step
set -uo pipefail
source "$(dirname "$0")/lib.sh"
need_cluster
RATES=("$@"); [ ${#RATES[@]} -gt 0 ] || RATES=(10 100 1000)
SECS="${SECS:-10}"
pf_start || exit 1
TAG=$(date -u +%H%M%S)
printf '%-6s %8s %8s %10s %12s %13s  %s\n' step rate sent fp_sent kafka_step offset_delta verdict
for i in "${!RATES[@]}"; do
  r=${RATES[$i]}; s="s$((i + 1))-$TAG"; run="ramp-$s"
  e0=$(kafka_end); read -r f0 _ < <(python3 "$ROOT/scripts/mm/fp-sent.py")
  job_apply ramp.yaml "STEP=$s" "RATE=$r" "SECONDS=$SECS" "RUN=$run"
  k -n "$NS" wait --for=condition=complete "job/ramp-$s" --timeout=$((SECS + 120))s >/dev/null || { fail "step $s job failed"; continue; }
  sent=$(k -n "$NS" logs "job/ramp-$s" | sed -n 's/^SENT \([0-9]*\).*/\1/p')
  # settle: Kafka branch pending 0 and the end offset unchanged for 5 s
  last=-1
  for _ in $(seq 60); do
    read -r f1 p1 < <(python3 "$ROOT/scripts/mm/fp-sent.py"); e1=$(kafka_end)
    [ "$p1" = 0 ] && [ "$e1" = "$last" ] && break; last=$e1; sleep 5
  done
  d=$((e1 - e0))
  ks=$(k -n "$NS" exec kafka-0 -- /opt/kafka/bin/kafka-console-consumer.sh --bootstrap-server localhost:9092 --topic lab-events \
        --partition 0 --offset "$e0" --max-messages "$d" --timeout-ms 20000 2>/dev/null | grep -c "\"$run-" || true)
  if [ -n "$sent" ] && [ "$sent" = "$((f1 - f0))" ] && [ "$sent" = "$ks" ]; then v=PASS; pass "step $s: $sent = $((f1 - f0)) = $ks"
  else v=FAIL; fail "step $s: sent $sent, FlowPorts $((f1 - f0)), Kafka $ks"; fi
  printf '%-6s %8s %8s %10s %12s %13s  %s\n' "s$((i + 1))" "$r/s" "$sent" "$((f1 - f0))" "$ks" "$d" "$v"
done
echo "offset_delta = all records the topic gained in the step (other flows included); kafka_step = records of this step's run"
result "load-ramp ${RATES[*]}"
