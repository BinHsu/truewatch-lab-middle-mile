#!/usr/bin/env bash
# Step the volume up and reconcile at every step. What is sent and counted depends on the chapter (default: the CEF
# path of the full stack, as in chapters 7 and 10):
#   CHAPTER=6   Kafka only: records produced (acks=all) = Kafka end offset gained in the step     default 10 100 1000 /s
#   CHAPTER=7   CEF lines sent = FlowPorts sent to Kafka = Kafka records of the step              default 10 100 1000 /s
#   CHAPTER=8   HTTP requests answered = server spans in Kafka (app -> DataKit -> FlowPorts)      default 5 20 /s
#   CHAPTER=9   as 8, and = NetFlowScout wire events in Kafka, one per request                     default 5 20 /s
#   CHAPTER=10  as 7 (then scripts/mm/broker-drill.sh)
#   TRAINEE=<name> [CHAPTER=N] [SECS=10] scripts/mm/load-ramp.sh [rates...]
set -uo pipefail
source "$(dirname "$0")/lib.sh"
need_cluster
CHAPTER="${CHAPTER:-}"
case "$CHAPTER" in 6) MODE=kafka ;; 8) MODE=span ;; 9) MODE=wire ;; ""|7|10) MODE=cef ;;
  *) echo "FAIL CHAPTER must be 6-10 or empty, got '$CHAPTER'"; exit 2 ;; esac
RATES=("$@")
if [ ${#RATES[@]} -eq 0 ]; then case $MODE in span|wire) RATES=(5 20) ;; *) RATES=(10 100 1000) ;; esac; fi
SECS="${SECS:-10}"
TAG=$(date -u +%H%M%S)
LABEL="load-ramp${CHAPTER:+ chapter $CHAPTER} (${RATES[*]} /s, ${SECS}s per step)"

ramp_kafka() {  # chapter 6: the Kafka producer perf tool inside the broker pod, acks=all, 100-byte records
  printf '%-6s %8s %8s %13s  %s\n' step rate sent offset_delta verdict
  for i in "${!RATES[@]}"; do
    r=${RATES[$i]}; n=$((r * SECS)); e0=$(kafka_end)
    out=$(k -n "$NS" exec kafka-0 -- env KAFKA_HEAP_OPTS=-Xmx128m /opt/kafka/bin/kafka-producer-perf-test.sh --topic lab-events \
          --num-records "$n" --throughput "$r" --record-size 100 --producer-props bootstrap.servers=localhost:9092 acks=all 2>&1 | tail -1)
    sent=$(printf '%s' "$out" | sed -n 's/^\([0-9]*\) records sent.*/\1/p')
    e1=$(kafka_end); d=$((e1 - e0))
    if [ "$sent" = "$n" ] && [ "$d" = "$n" ]; then v=PASS; pass "step s$((i + 1)): produced $sent = offset delta $d"
    else v=FAIL; fail "step s$((i + 1)): asked $n, produced '${sent}', offset delta $d"; fi
    printf '%-6s %8s %8s %13s  %s\n' "s$((i + 1))" "$r/s" "${sent:-?}" "$d" "$v"
  done
}

ramp_cef() {  # chapters 7 and 10: CEF lines to the FlowPorts socket flow, many lines per connection
  pf_start || exit 1
  printf '%-6s %8s %8s %10s %12s %13s  %s\n' step rate sent fp_sent kafka_step offset_delta verdict
  for i in "${!RATES[@]}"; do
    r=${RATES[$i]}; s="s$((i + 1))-$TAG"; run="ramp-$s"
    e0=$(kafka_end); read -r f0 _ < <(python3 "$ROOT/scripts/mm/fp-sent.py"); t_step=$(date +%s)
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
    if [ "${LATENCY:-}" = 1 ]; then  # week 3 (scripts/aws/eks-stack.sh ramp): latency and cost of the step
      lat=$(k -n "$NS" exec kafka-0 -- /opt/kafka/bin/kafka-console-consumer.sh --bootstrap-server localhost:9092 --topic lab-events \
            --partition 0 --offset "$e0" --max-messages "$d" --timeout-ms 20000 --formatter-property print.timestamp=true 2>/dev/null \
            | python3 "$ROOT/scripts/mm/latency.py" "$run-") || fail "step $s: no latency ($lat)"
      el=$(( $(date +%s) - t_step ))
      echo "LATENCY step $s: $lat (generator rt -> Kafka LogAppendTime)"
      echo "COST step $s: $el s x ${COST_PER_HOUR:-?} USD/h = $(python3 -c "import sys;print(f'{int(sys.argv[1])*float(sys.argv[2])/3600:.5f}')" "$el" "${COST_PER_HOUR:-0}") USD (list prices, not billing)"
    fi
  done
  echo "offset_delta = all records the topic gained in the step (other flows included); kafka_step = records of this step's run"
}

ramp_http() {  # chapters 8 and 9: HTTP requests with a traceparent per step; spans (and wire events) counted in Kafka
  # the app pod must have been Ready for 20 s (as probe.sh): a fresh pod refused the first request
  since=$(k -n "$NS" get pod -l app.kubernetes.io/name=app -o jsonpath='{.items[0].status.conditions[?(@.type=="Ready")].lastTransitionTime}')
  age=$(( $(date -u +%s) - $(python3 -c "import datetime,sys;print(int(datetime.datetime.strptime(sys.argv[1],'%Y-%m-%dT%H:%M:%SZ').replace(tzinfo=datetime.timezone.utc).timestamp()))" "$since") ))
  [ "$age" -lt 20 ] && { echo "app Ready for ${age}s, waiting $((20 - age))s"; sleep $((20 - age)); }
  printf '%-6s %8s %8s %8s %8s  %s\n' step rate sent spans wire verdict
  for i in "${!RATES[@]}"; do
    r=${RATES[$i]}; m=$(printf '%04x' $(( (10#$TAG * 7 + i) % 65536 ))); e0=$(kafka_end)
    job_apply http-ramp.yaml "MARKER=$m" "RATE=$r" "SECONDS=$SECS"
    k -n "$NS" wait --for=condition=complete "job/http-ramp-$m" --timeout=$((SECS + 180))s >/dev/null || { fail "step $m job failed"; continue; }
    sent=$(k -n "$NS" logs "job/http-ramp-$m" | sed -n 's/^SENT \([0-9]*\).*/\1/p')
    # settle: DataKit and NetFlowScout send in batches; read until the counts reach sent or stop moving (3 reads)
    prev=""; same=0
    for _ in $(seq 30); do
      e1=$(kafka_end); d=$((e1 - e0))
      read -r sp spd wi wid < <(k -n "$NS" exec kafka-0 -- /opt/kafka/bin/kafka-console-consumer.sh --bootstrap-server localhost:9092 \
          --topic lab-events --partition 0 --offset "$e0" --max-messages "$d" --timeout-ms 20000 2>/dev/null | python3 "$ROOT/scripts/mm/count-run.py" "5eed$m")
      cur="$sp $wi"
      if [ "$sp" = "$sent" ] && { [ $MODE = span ] || [ "$wi" = "$sent" ]; }; then break; fi
      if [ "$cur" = "$prev" ]; then same=$((same + 1)); [ $same -ge 3 ] && break; else same=0; fi
      prev=$cur; sleep 5
    done
    ok=1; w="-"; wtxt=""
    { [ -n "$sent" ] && [ "$sent" -gt 0 ] && [ "$sp" = "$sent" ] && [ "$spd" = "$sent" ]; } || ok=0
    if [ $MODE = wire ]; then
      w=$wi; wtxt=" = wire events $wi"
      { [ "$wi" = "$sent" ] && [ "$wid" = "$sent" ]; } || ok=0
    fi
    if [ $ok = 1 ]; then v=PASS; pass "step s$((i + 1)) (trace 5eed$m): requests $sent = server spans $sp$wtxt"
    else v=FAIL; fail "step s$((i + 1)) (trace 5eed$m): requests ${sent:-?}, server spans $sp ($spd traces), wire events $wi ($wid traces)"; fi
    printf '%-6s %8s %8s %8s %8s  %s\n' "s$((i + 1))" "$r/s" "${sent:-?}" "$sp" "$w" "$v"
  done
  echo "spans = server spans with this step's trace prefix (one per request expected); wire = NetFlowScout http_request events"
}

case $MODE in kafka) ramp_kafka ;; cef) ramp_cef ;; span|wire) ramp_http ;; esac
result "$LABEL"
