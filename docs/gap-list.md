# Gap list: what this lab lacks for weeks 2 and 3

Effort: **S** = under half a day, **M** = one to two days, **L** = three days or more. "Checked" means looked at on
2026-12-01; "inferred" means not yet tried.

| # | Gap | Why it matters | Effort | State |
|---|---|---|---|---|
| 1 | Kubernetes manifests: kustomize base + `overlays/local` | Week 2 runs on k3s, not compose | M | **Done**: full stack in one apply (`scripts/mm/up.sh`), re-run on 2026-12-01 after the split in #2 (same rendered objects) |
| 2 | Per-day steps of the manifests (Day 6 Kafka only, Day 7 + FlowPorts, Day 8 + DataKit/app, Day 9 + NetFlowScout) | The plan teaches one piece per day; one big apply skips the lesson | S-M | **Done** 2026-12-01: components in `k8s/components/`, one overlay per chapter in `k8s/chapters/ch06`-`ch10`, `scripts/mm/chapter.sh N`, chapter-aware `load-ramp.sh`, `broker-drill.sh`. Run of chapters 6 to 10 in order on colima `mm-local`, each with check-clean, load-ramp and verify-empty `RESULT PASS`: [docs/runs/2026-12-01-chapters/](runs/2026-12-01-chapters/) |
| 3 | `overlays/eks`: EBS storage class, node architecture selector, LoadBalancer or port-forward for the UI | Week 3 | M | Not started |
| 4 | The three check scripts on AWS: check-clean / verify-empty over EKS, node groups, EC2, ELB, EBS, ENI, NAT, EIP, S3, CloudWatch log groups by prefix and tags | Same interface local and cloud; the observer runs the same read-only scripts | M | **Done offline** 2026-12-04 for chapter 11: `scripts/aws/` (check-credentials, check-clean, verify-empty; read-only calls only), offline self-test `scripts/aws/test/selftest.py` (one leftover per type must FAIL, other people's resources must not print). Not yet run against a real account. ENIs, CSI volumes and Kubernetes load balancers are found by the cluster name in their tags or description |
| 5 | load-ramp on AWS with cost and latency per step | Owner standard for week 3 | M | Not started. Cost per tag depends on #9 |
| 6 | x86 (amd64) support | Most EKS node groups and many laptops are amd64; the lab pins arm64 only (`scripts/fetch-vendor.sh`, Python lock) | M | Checked: FlowPorts publishes `linux_amd64` tarballs (0.5.6 and 0.5.18 downloadable); NetFlowScout publishes amd64 builds of the same 0.3.0 development snapshot. Needs: per-arch hashes, a multi-arch image build, a Python lock for amd64, one full run. Workaround for week 3: arm64 (Graviton) nodes |
| 7 | NetFlowScout comes only from a development channel | A trainee course on a dev build can break without notice | S to record, outside our control to fix | Checked: `releases.json` lists `development` and `historical` channels only, no stable release. Keep the pinned hash; re-check before each cohort |
| 8 | AWS-native perimeter sources (ALB access logs, VPC flow logs, WAF logs) as an option to the fictional CEF device | Real perimeter data in week 3 (Day 14) | M per source | Not started. Each needs a FlowPorts input (S3 or CloudWatch path) and a join rule; delivery delays differ per source |
| 9 | Cost-allocation tag `Owner` activated in the AWS account | Without it, cost per trainee cannot be read by tag; only estimated | S, but it is an account setting | **Needs a decision by the account's administrators**; this lab does not change it |
| 10 | Week-1 checks in the same form | Week 1 needs the same `PASS`/`FAIL`/`RESULT` checks | S | **Done** in first-mile v0.4.0: `scripts/check/` (check-credentials, check-clean, load-ramp, verify-empty) |
| 11 | FlowPorts version | Pinned 0.5.6; 0.5.18 is current on the downloads page | S to check, M to re-run all counts | Not started. Appendix findings A1/A2 not re-tested on newer versions |
| 12 | TrueWatch destination on Kubernetes | Optional in week 2, used on Day 13 | S | Not started; the setup script already supports it in compose |
| 13 | Day pages: the "What competitors call it" tables | Internal training material | done for 15 days | Each row links a vendor doc page checked on 2026-12-01 |

Not in scope of this list: keep-alive / NAT joins, multi-partition Kafka, the native FlowPorts `syslog` source.
