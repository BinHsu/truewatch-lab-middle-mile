#!/usr/bin/env python3
"""End-to-end latency of one load-ramp step, from the Kafka copy: device send time -> time the broker stored the record.

    kafka-console-consumer ... --formatter-property print.timestamp=true | python3 scripts/mm/latency.py <run-prefix>

Each CEF line carries rt = the generator's clock when it wrote the line (scripts/mm/ramp-gen.py); the pipeline
flowports/pipelines/cef.p makes rt the row time (`timestamp`, ns). The topic must use
message.timestamp.type=LogAppendTime (k8s/overlays/eks sets it), so the record time (ms) is the broker's clock when it
appended the record. LogAppendTime - rt is therefore "generator -> FlowPorts -> broker", measured with two clocks in
the same cluster (NTP-synced on EKS; not corrected here).
CreateTime is refused: FlowPorts copies the row time into it, so CreateTime - rt is 0 whatever the real latency is.
Prints one line: "p50 <ms> ms p95 <ms> ms max <ms> ms n <records>" for records whose cef_probe_run starts with the
prefix; exit 1 when there is none or when a record of the step carries CreateTime.
"""
import json
import re
import sys

if len(sys.argv) != 2:
    sys.exit("usage: latency.py <run-prefix>")
pre = sys.argv[1]
lat = []
for line in sys.stdin:
    m = re.match(r"(CreateTime|LogAppendTime):(\d+)\t(?:Offset:\d+\t)?(.*)$", line.rstrip("\n"))
    if not m:
        continue
    try:
        j = json.loads(m[3])
    except ValueError:
        continue
    run = str((j.get("tags") or {}).get("cef_probe_run") or (j.get("fields") or {}).get("cef_probe_run") or "")
    if run.startswith(pre) and j.get("timestamp") is not None:
        if m[1] == "CreateTime":
            print("records carry CreateTime, which FlowPorts copies from rt: set message.timestamp.type=LogAppendTime")
            sys.exit(1)
        lat.append(int(m[2]) - int(j["timestamp"]) / 1e6)
if not lat:
    print(f"no records of run {pre}")
    sys.exit(1)
lat.sort()


def q(p):
    return lat[min(len(lat) - 1, int(round(p * (len(lat) - 1))))]


print(f"p50 {q(0.5):.0f} ms p95 {q(0.95):.0f} ms max {lat[-1]:.0f} ms n {len(lat)}")
