#!/usr/bin/env python3
"""Chapter 14: find each probe request of the Kafka copy in the VPC flow logs, by client IP + client port.

    python3 scripts/aws/flowlog-join.py <kafka-dump.txt> <filter-log-events.json> --trace-prefix 5eed<m>

Kafka side: NetFlowScout's http_request events with the probe's trace prefix carry client_ip and client_port (the
same fields scripts/join-kafka.py joins on). AWS side: `aws logs filter-log-events` output of the chapter-14 log
group; each message is a default-format (version 2) flow record:
    version account-id interface-id srcaddr dstaddr srcport dstport protocol packets bytes start end action log-status
A request is found when a record has srcaddr = client_ip, srcport = client_port, dstport 8080 and protocol 6 (TCP).
Prints one line per request and "<found>/<n> probe requests found in the VPC flow logs"; exit 0 only when all are
found (and n > 0). The account id inside the records is never printed.
"""
import argparse
import json
import re

ap = argparse.ArgumentParser()
ap.add_argument("dump")
ap.add_argument("events")
ap.add_argument("--trace-prefix", required=True)
a = ap.parse_args()


def g(j, k):
    v = (j.get("tags") or {}).get(k, (j.get("fields") or {}).get(k))
    return None if v in (None, "") else str(v)


wire = {}
for line in open(a.dump, encoding="utf-8"):
    m = re.match(r"(?:CreateTime|LogAppendTime):(\d+)\tOffset:(\d+)\t(.*)$", line.rstrip("\n"))
    if not m:
        continue
    try:
        j = json.loads(m[3])
    except ValueError:
        continue
    if not isinstance(j, dict) or j.get("measurement") != "netflowscout" or not str(g(j, "nfs_event") or "").endswith("http_request"):
        continue
    tid = g(j, "trace_id") or ""
    if tid.startswith(a.trace_prefix) and g(j, "client_ip") and g(j, "client_port"):
        wire[tid] = (g(j, "client_ip"), g(j, "client_port"), int(m[2]))

flows = {}
for e in json.load(open(a.events)).get("events", []):
    f = e.get("message", "").split()
    if len(f) < 14 or f[0] != "2" or f[3] == "-":
        continue
    _, _, eni, src, dst, sport, dport, proto = f[:8]
    if dport == "8080" and proto == "6":
        flows.setdefault((src, sport), []).append((eni, dst, f[10], f[11], f[12]))

found = 0
for tid, (ip, port, off) in sorted(wire.items()):
    hit = flows.get((ip, port), [])
    found += bool(hit)
    if hit:
        eni, dst, start, end, action = hit[0]
        print(f"trace {tid}  wire offset {off}  client {ip}:{port}  flow on {eni} -> {dst}:8080 {action} "
              f"window {start}-{end} ({len(hit)} record(s))")
    else:
        print(f"trace {tid}  wire offset {off}  client {ip}:{port}  flow record: none yet")
print(f"{found}/{len(wire)} probe requests found in the VPC flow logs")
raise SystemExit(0 if wire and found == len(wire) else 1)
