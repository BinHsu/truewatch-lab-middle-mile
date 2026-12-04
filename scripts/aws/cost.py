#!/usr/bin/env python3
"""Cost of the chapter-12 cluster per hour, from list prices (us-east-1, on-demand). An estimate, not billing.

    python3 scripts/aws/cost.py              # table
    python3 scripts/aws/cost.py --per-hour   # one number (USD/h), used by scripts/aws/eks-stack.sh ramp

Billed cost per trainee needs the Owner tag activated as a cost-allocation tag (docs/gap-list.md row 9); until the
account's administrators decide that, the course multiplies these prices by the time each step ran.
NODE_TYPE / NODES / ROOT_GB / KAFKA_GB follow scripts/aws/eks-updown.sh (CHAPTER=12 defaults).
Prices: EKS cluster and t4g.small were read from the AWS public price list on 2026-12-04; t4g.medium is twice
t4g.small (AWS prices a size step linearly within the family; not re-read); gp3 storage and public IPv4 are list
prices not re-read on that day. Usage-priced items (data out to the internet, CloudWatch Logs ingestion, ECR storage
for ~1 GB of images) are named but not added: they depend on volume, see the per-step lines.
"""
import os
import sys

PRICE_H = {"t4g.small": 0.0168, "t4g.medium": 0.0336, "t4g.large": 0.0672}
EKS_H = 0.10
IPV4_H = 0.005
GP3_GB_MONTH = 0.08
HOURS_MONTH = 730

node = os.environ.get("NODE_TYPE", "t4g.medium")
n = int(os.environ.get("NODES", "2"))
root_gb = int(os.environ.get("ROOT_GB", "20"))
kafka_gb = int(os.environ.get("KAFKA_GB", "2"))
if node not in PRICE_H:
    sys.exit(f"cost.py: no list price for {node} here; add it to PRICE_H with its source")
rows = [("EKS cluster (standard support)", EKS_H),
        (f"{n} x {node}", n * PRICE_H[node]),
        (f"{n} x public IPv4", n * IPV4_H),
        (f"gp3 {n} x {root_gb} GiB root + {kafka_gb} GiB Kafka", (n * root_gb + kafka_gb) * GP3_GB_MONTH / HOURS_MONTH)]
total = sum(v for _, v in rows)
if "--per-hour" in sys.argv:
    print(f"{total:.4f}")
    sys.exit(0)
for name, v in rows:
    print(f"INFO cost {name:<40} {v:.4f} USD/h")
print(f"INFO cost total {total:.4f} USD/h (list prices, not billing; not added: data out, CloudWatch Logs, ECR storage)")
