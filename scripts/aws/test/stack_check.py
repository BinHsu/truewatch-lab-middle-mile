#!/usr/bin/env python3
"""Offline check of what k8s/overlays/eks promises for a 2 x t4g.medium cluster. Needs .tools/bin/kubectl; no cluster.

    python3 scripts/aws/test/stack_check.py                 # renders k8s/overlays/eks
    python3 scripts/aws/test/stack_check.py <rendered.yaml> # checks a file instead (used to show that old state fails)

1. No pod can stay Pending for memory, wherever the scheduler puts the pods: the requests of ALL lab pods, one DataKit
   and the EKS system pods together fit on ONE node. A container without a request counts with its limit, which is what
   Kubernetes does.
2. The topic job creates lab-events with message.timestamp.type=LogAppendTime (scripts/mm/latency.py needs it).

3. The app is replaced, not rolled (strategy Recreate), so a changed image needs no room for a second app pod.

Node size: a t4g.medium offered 3.2 GiB allocatable in the real run of 2026-12-04 (EKS 1.35, AL2023). System pods,
worst case on one node (from the add-ons' default requests, not measured): 2 CoreDNS x 70, 2 EBS CSI controllers x
240, 1 EBS CSI node pod x 120 = 740 MiB. `kubectl describe node` shows the real numbers.
"""
import os
import re
import subprocess
import sys

REPO = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../.."))
ALLOCATABLE, SYSTEM = 3270, 740
UNIT = {"Mi": 1, "Gi": 1024}

if len(sys.argv) > 1:
    text = open(sys.argv[1], encoding="utf-8").read()
else:
    kubectl = os.path.join(REPO, ".tools/bin/kubectl")
    if not os.access(kubectl, os.X_OK):
        sys.exit("FAIL .tools/bin/kubectl missing: run scripts/mm/fetch-kubectl.sh")
    text = subprocess.run([kubectl, "kustomize", os.path.join(REPO, "k8s/overlays/eks")], check=True,
                          capture_output=True, text=True).stdout


def mib(v):
    m = re.fullmatch(r"(\d+)(Mi|Gi)", v)
    if not m:
        sys.exit(f"FAIL memory value '{v}' not understood")
    return int(m[1]) * UNIT[m[2]]


bad, total, n, topic, app = 0, 0, 0, "", ""
for doc in re.split(r"^---$", text, flags=re.M):
    kind = re.search(r"^kind: (\w+)", doc, re.M)
    name = re.search(r"^  name: (\S+)", doc, re.M)
    if not kind or kind[1] not in ("Deployment", "StatefulSet", "DaemonSet", "Job"):
        continue
    if kind[1] == "Job":
        topic += doc
        continue
    if name[1] == "app":
        app = doc
    # kustomize sorts keys: resources: / limits: / memory: / requests: / memory:
    for m in re.finditer(r"^( +)resources:\n((?:\1 +.*\n)+)", doc, re.M):
        lim = re.search(r"limits:\n(?: +cpu: .*\n)? +memory: (\S+)", m[2])
        req = re.search(r"requests:\n(?: +cpu: .*\n)? +memory: (\S+)", m[2])
        if not lim and not req:
            continue  # a volume claim
        v = mib((req or lim)[1])
        total += v
        n += 1
        print(f"INFO {kind[1]} {name[1]}: request {v} MiB{'' if req else ' (from the limit)'}")
if n < 5:
    print(f"FAIL only {n} containers with memory settings found, expected 5")
    bad += 1
need = total + SYSTEM
ok = need <= ALLOCATABLE
print(f"{'PASS' if ok else 'FAIL'} memory: lab {total} + system {SYSTEM} = {need} MiB, one t4g.medium offers about {ALLOCATABLE}")
bad += not ok
ok = re.search(r"- --config\n +- message\.timestamp\.type=LogAppendTime\n", topic) is not None
print(f"{'PASS' if ok else 'FAIL'} topic lab-events is created with message.timestamp.type=LogAppendTime")
bad += not ok
ok = re.search(r"^  strategy:\n    type: Recreate\n", app, re.M) is not None
print(f"{'PASS' if ok else 'FAIL'} deployment app is replaced, not rolled (strategy Recreate)")
bad += not ok
print(f"RESULT {'PASS' if not bad else 'FAIL'} stack_check")
sys.exit(1 if bad else 0)
