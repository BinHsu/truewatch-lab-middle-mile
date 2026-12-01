#!/usr/bin/env python3
"""Count the records of one HTTP ramp step in Kafka records read from stdin (one JSON record per line, as the Kafka
console consumer prints them). Prints '<spans> <span_traces> <wire> <wire_traces>': server spans and NetFlowScout
http_request wire events whose trace id starts with the given prefix, total and distinct trace ids.
Same record selection as scripts/join-kafka.py.     count-run.py 5eed<marker>
"""
import json
import sys

prefix = sys.argv[1]


def g(j, k):
    v = (j.get("tags") or {}).get(k, (j.get("fields") or {}).get(k))
    return None if v in (None, "") else v


spans, wire = [], []
for line in sys.stdin:
    try:
        j = json.loads(line)
    except ValueError:
        continue
    tid = str(g(j, "trace_id") or "")
    if not tid.startswith(prefix):
        continue
    if j.get("category") == "tracing" and str(g(j, "span_kind")) in ("server", "2"):
        spans.append(tid)
    elif j.get("measurement") == "netflowscout" and str(g(j, "nfs_event") or "").endswith("http_request"):
        wire.append(tid)
print(len(spans), len(set(spans)), len(wire), len(set(wire)))
