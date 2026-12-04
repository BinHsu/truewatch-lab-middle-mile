#!/usr/bin/env python3
"""Turn a week-2 Job from k8s/jobs/ (already filled in by scripts/mm/lib.sh job_apply) into its EKS form.

    ... | python3 -I scripts/aws/eks-job.py <registry> <trainee> [<chapter>]   (stdin -> stdout, used when MM_TARGET=eks;
    chapter 12 = week 3, the default; 17 = week 4, the Terraform-built cluster)

Three changes, and only these: the probe image mm-<trainee>-probe:local becomes
<registry>/tw-mile-<trainee>-c12-probe:local with imagePullPolicy IfNotPresent (nodes cannot see a laptop's images);
the pod asks for an arm64 node (gap list row 6); and it must not run on the node of the app pod, so chapter 14 can see
the probe's requests cross from one node's network interface to the other's in the VPC flow logs. Text in, text out:
the templates are small and fixed, so no YAML library is needed. Exits 1 if a template does not have the expected
lines (a template changed: fix this script rather than apply a half-converted Job).
"""
import re
import sys

if len(sys.argv) not in (3, 4) or not sys.argv[1] or not re.fullmatch(r"[a-z0-9]+", sys.argv[2]) \
        or sys.argv[3:] not in ([], ["12"], ["17"]):
    sys.exit("usage: eks-job.py <registry> <trainee> [12|17]   (registry missing: run scripts/aws/eks-stack.sh images)")
reg, t = sys.argv[1], sys.argv[2]
ch = sys.argv[3] if len(sys.argv) == 4 else "12"
src = sys.stdin.read()
out, n_img, n_pull, n_rp = [], 0, 0, 0
for line in src.splitlines():
    m = re.match(r"^(\s*)image: mm-" + t + r"-probe:local\s*$", line)
    if m:
        out.append(f"{m[1]}image: {reg}/tw-mile-{t}-c{ch}-probe:local")
        n_img += 1
        continue
    if re.match(r"^\s*imagePullPolicy: Never\s*$", line):
        out.append(line.replace("Never", "IfNotPresent"))
        n_pull += 1
        continue
    out.append(line)
    m = re.match(r"^(\s*)restartPolicy: Never\s*$", line)
    if m:
        i = m[1]
        out += [f"{i}nodeSelector: {{kubernetes.io/arch: arm64}}",
                f"{i}affinity:",
                f"{i}  podAntiAffinity:",
                f"{i}    requiredDuringSchedulingIgnoredDuringExecution:",
                f"{i}      - labelSelector: {{matchLabels: {{app.kubernetes.io/name: app}}}}",
                f"{i}        topologyKey: kubernetes.io/hostname"]
        n_rp += 1
if (n_img, n_pull, n_rp) != (1, 1, 1):
    sys.exit(f"eks-job.py: expected one probe image, one imagePullPolicy Never and one restartPolicy line, "
             f"got {n_img}/{n_pull}/{n_rp}")
print("\n".join(out))
