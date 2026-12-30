# Middle-mile lab plan: fifteen chapters

This lab is chapters 6-15 of a self-paced course of fifteen chapters, for new colleagues, customers and anyone curious
(course table: [README](../README.md#course-chapters-1-15)). A chapter is one self-paced unit; a new hire may take one
per working day, so the plan also calls a chapter a "day". Each chapter adds one piece, ends with three checks that
print `PASS` or `FAIL`, and ends with a short page the reader fills in ([docs/days/](days/)). Public information only:
readers bring their own TrueWatch workspace and, for chapters 11-15, their own AWS account. "Trainee" below means
the reader; `TRAINEE` is the name that scopes their objects.

| Week | Where it runs | Days | Lab |
|---|---|---|---|
| 1 | Docker Compose on the trainee's laptop | Day 1-5 | [truewatch-lab-first-mile v0.4.0](https://github.com/BinHsu/truewatch-lab-first-mile/tree/v0.4.0), with its own check scripts (`scripts/check/`) |
| 2 | Local Kubernetes (colima with k3s, profile `mm-local`) | Day 6-10 | this repository, one overlay per chapter in `k8s/chapters/ch06`-`ch10` |
| 3 | AWS: an EKS cluster the trainee builds, runs and deletes in their own AWS account | Day 11-15 | this repository, `scripts/aws/` and `k8s/overlays/eks` (chapter 12 on) |

One day = one version. If a cohort needs two days per step, pair the days (6+7, 8+9, 10 alone, and so on): each
version's checks stand on their own, so a pairing changes the calendar, not the content.

## The story (weeks 2 and 3)

A scripted probe attacks a small test app. Three witnesses record it: Beacon in the app (security findings tied to the
request span), NetFlowScout on the wire (each HTTP request with its `traceparent`), and a fictional perimeter device
(one CEF line per request). One FlowPorts instance receives all three and delivers every record to Kafka (and,
optionally, to TrueWatch). The views are joined by `trace_id`, then by client IP + source port, then by client IP +
path + device time. DataKit runs as a DaemonSet, the way customers run it on Kubernetes.

The compose version of the same story, with the counts we measured, is in the [README](../README.md).

## One standard for every day of weeks 2 and 3

Every version ships the same three checks, with the same interface on the laptop and on AWS. Each prints one
`PASS ...` or `FAIL ...` line per item and a last line `RESULT PASS <check>` or `RESULT FAIL <check> (<n> failing
checks)`; the exit code is 0 only for `RESULT PASS`.

1. **check-clean** (before starting): nothing of *this trainee* is left from an earlier run.
2. **load-ramp**: send traffic in steps (for example 10 -> 100 -> 1000 events/s) and reconcile at each step:
   records sent = Kafka end offset (= TrueWatch rows when that destination is on). On AWS also record cost and latency
   per step.
3. **teardown + verify-empty**: delete everything, then prove the trainee's name prefix and tags return nothing.

Naming: every resource is `mm-<trainee>-...` (the Kubernetes namespace is `mm-<trainee>`); every object carries
`Owner=<trainee>` and `Purpose=truewatch-lab-middle-mile` as labels (Kubernetes) or tags (AWS). `<trainee>` is
lowercase letters and digits; the scripts read it from `TRAINEE` (default `t01`).

Week-2 scripts: `scripts/mm/check-clean.sh`, `scripts/mm/chapter.sh N`, `CHAPTER=N scripts/mm/load-ramp.sh`,
`scripts/mm/broker-drill.sh` (chapter 10), `scripts/mm/teardown.sh`, `scripts/mm/verify-empty.sh`, with
`scripts/mm/fetch-kubectl.sh` and `scripts/mm/cluster-up.sh` to prepare.

Week-2 manifests: one kustomize component per piece in `k8s/components/` (namespace, kafka, flowports, datakit, app,
netflowscout) and one overlay per chapter in `k8s/chapters/chNN`, each the previous chapter plus its new piece.
`scripts/mm/chapter.sh N` applies `ch06`, then `ch07`, ... up to `chNN`, each on top of the last, so a reader who
kept chapter N-1 running and one who starts from empty end up with the same objects. The full stack in one apply is
still `k8s/overlays/local` (`scripts/mm/up.sh`); it renders the same objects as `ch10`. Week-1 checks are the
first-mile lab's own (`scripts/check/` in v0.4.0) and have the same `PASS`/`FAIL`/`RESULT` form.

---

## Week 1: first-mile, chapters 1-5

The first-mile lab, [v0.4.0](https://github.com/BinHsu/truewatch-lab-first-mile/tree/v0.4.0), carries chapters 1-5 and its own four checks in `scripts/check/`:
`check-credentials.sh` (chapter 1: owl present, API key accepted, DataWay token from the same workspace),
`check-clean.sh` (no container, volume, network or image of its Compose project), `load-ramp.sh [counts...]` (per step,
points sent = points found in the reader's workspace under that step's `run=` marker; default `5 50`) and
`verify-empty.sh`. Each chapter's earlier tags show the lab as it was when that chapter shipped; the check scripts are
run from v0.4.0 whichever chapter the reader is on. Its README has the course table for chapters 1-5 and links back
here.

| Day | First-mile tags | Ingest path or topic |
|---|---|---|
| 1 | `v0.0.1` | DataWay: HTTP line protocol straight to the workspace |
| 2 | `v0.0.2` | DataKit: line protocol to a local DataKit, which forwards |
| 3 | `v0.0.3` | DDTrace span + DogStatsD metric through DataKit |
| 4 | `v0.0.4`, `v0.1.0`, `v0.1.1` | OpenTelemetry (OTLP metric + span) through DataKit; payload-contract tests in the emitter image |
| 5 | `v0.2.0`, `v0.3.0` | Monitor + alert policy + email + dashboard as Terraform; then read-only queries over MCP |

Day 5 is the heaviest day (Terraform closed loop plus MCP). If a reader runs long, the MCP part (`v0.3.0`) can be an
optional extension; the Terraform loop is the part that carries into weeks 2 and 3 (teardown = `terraform destroy`).

Also note: first-mile pins DataKit 2.7.1; this lab pins 2.19.1. Readers meet two DataKit versions in two weeks.

### Day 1: DataWay, the shortest path

- **Goal**: write one metric and one log to a TrueWatch workspace over HTTP and find them again.
- **Trainee steps**: credentials per first-mile `docs/runbooks/owl-cli-credentials.md`; `--dry-run` first, then
  `EMIT_MODE=dataway` through the `emit` compose service; find the rows (first-mile `docs/runbooks/dataway-emit.md`).
- **Checks** (first-mile `scripts/check/`): `check-credentials.sh` then `check-clean.sh` -> `RESULT PASS`;
  `EMIT_MODE=dataway bash scripts/check/load-ramp.sh` -> per step points sent = points found, `RESULT PASS`;
  teardown (`docker compose down --volumes`) then `verify-empty.sh` -> `RESULT PASS`.
- **Not covered**: DataKit, traces, alerting.
- Day page: [day01.md](days/day01.md)

### Day 2: DataKit in front

- **Goal**: route the same data through a local DataKit and see what DataKit adds (host tags, batching).
- **Trainee steps**: `docker compose --profile datakit up -d datakit`; `EMIT_MODE=datakit` emit; runbook
  `docs/runbooks/datakit-emit.md`.
- **Checks**: `check-clean.sh`; `EMIT_MODE=datakit bash scripts/check/load-ramp.sh` -> points sent = points found per
  step; teardown `docker compose --profile datakit down --volumes --rmi all`, then `verify-empty.sh` (no container,
  volume, network or image of the project).
- **Not covered**: DataKit on Kubernetes (Day 8), DataKit's own inputs beyond the write API.
- Day page: [day02.md](days/day02.md)

### Day 3: DDTrace and StatsD

- **Goal**: send a span and a StatsD metric through DataKit and find both.
- **Trainee steps**: `EMIT_MODE=ddtrace` emit; runbook `docs/runbooks/ddtrace-emit.md`.
- **Checks**: `check-clean.sh`; find the span in APM by hand (first-mile's load-ramp counts metric points, not
  spans); teardown and `verify-empty.sh` as Day 2.
- **Not covered**: a real instrumented app (Day 8), trace context across services.
- Day page: [day03.md](days/day03.md)

### Day 4: OpenTelemetry, and testing what you send

- **Goal**: send OTLP metric + span through DataKit; run the payload-contract tests.
- **Trainee steps**: `EMIT_MODE=otel` emit; runbook `docs/runbooks/otel-emit.md`;
  `bash scripts/run-emit-payload-tests.sh`.
- **Checks**: `check-clean.sh`; `bash scripts/run-emit-payload-tests.sh` all pass (no skips counted as passes);
  teardown and `verify-empty.sh` as Day 2.
- **Not covered**: OTLP straight to a collector without DataKit (Day 8 route B in this lab).
- Day page: [day04.md](days/day04.md)

### Day 5: Monitor, alert, dashboard as code

- **Goal**: build monitor -> alert policy -> email -> dashboard with Terraform, fire it, then query with MCP.
- **Trainee steps**: first-mile `docs/runbooks/monitor-dashboard-tf.md` (`terraform apply`, fault inject, email
  arrives); optional `docs/runbooks/owl-mcp-cursor.md`.
- **Checks**:
  - check-clean: `check-clean.sh`, plus `terraform state list` empty (fresh state).
  - load-ramp: fault inject -> exactly one critical event and one email for the run.
  - teardown + verify-empty: `terraform destroy`; `terraform state list` empty; then `verify-empty.sh`.
- **Not covered**: remote Terraform state, alert routing beyond one email group.
- Day page: [day05.md](days/day05.md)

---

## Week 2: the same story on local Kubernetes

Preparation once per laptop: `scripts/mm/fetch-kubectl.sh` (kubectl pinned by SHA-256 into `.tools/`, gitignored)
and `scripts/mm/cluster-up.sh` (colima profile `mm-local` with Kubernetes). No other colima profile is touched.

### Day 6: Cluster, namespace, Kafka, and clean hands

- **Goal**: a namespace of your own with Kafka in it, and the habit of proving it gone afterwards.
- **Trainee steps**: `TRAINEE=<you> scripts/mm/check-clean.sh`; `scripts/mm/chapter.sh 6` (applies
  `k8s/chapters/ch06`: namespace `mm-<you>`, Kafka StatefulSet with a PVC, topic Job); produce a few records with the
  Kafka console producer; read the end offset; teardown.
- **Checks and expected output**:
  - check-clean: `PASS no namespace mm-<you>`, `PASS no PVC of <you> ...`, `PASS no image mm-<you>-* in profile
    mm-local`, ... `RESULT PASS check-clean`.
  - load-ramp (`CHAPTER=6`, Kafka only, the Kafka producer perf tool with `acks=all`): per step
    `PASS step s1: produced 100 = offset delta 100`, ... `RESULT PASS load-ramp chapter 6 ...`.
  - teardown + verify-empty: `RESULT PASS verify-empty`. Control: leave the PVC on purpose; verify-empty must print
    `FAIL PVCs left: mm-<you>/...` and `RESULT FAIL`.
- **Not covered**: multi-broker Kafka, multi-partition topics, storage classes other than k3s local-path.
- Day page: [day06.md](days/day06.md)

### Day 7: FlowPorts as the pipe, CEF at the perimeter

- **Goal**: run FlowPorts in the namespace, configure a socket flow with the CEF pipeline, deliver to Kafka.
- **Trainee steps**: `scripts/mm/chapter.sh 7` (applies `ch06` then `ch07`: + FlowPorts Deployment and Service;
  then configures FlowPorts through its admin API: Kafka destination, flows, publish, start); dump the topic.
- **Checks**: check-clean as Day 6; load-ramp (`CHAPTER=7`): per step `PASS step ...: <sent> = <FlowPorts sent> =
  <Kafka records of the step>` for the CEF flow at 10, 100 and 1000 lines/s; teardown + verify-empty PASS. By hand:
  the device row time equals CEF `rt`.
- **Not covered**: the native FlowPorts `syslog` source; TLS on the socket; updating a running socket flow (see
  appendix A2).
- Day page: [day07.md](days/day07.md)

### Day 8: The app, Beacon, and DataKit as a DaemonSet

- **Goal**: the test app with Beacon sends OTLP to the DataKit on its own node; DataKit forwards to FlowPorts.
- **Trainee steps**: `scripts/mm/chapter.sh 8` (applies `ch06`-`ch08`: + DataKit DaemonSet and the app
  Deployment); probe Job (story mode, 3 requests); dump the topic; `join-kafka.py` on the dump.
- **Checks**: check-clean; load-ramp (`CHAPTER=8`): per step, HTTP requests answered = server spans in Kafka with the
  step's trace prefix (app -> DataKit -> FlowPorts -> Kafka; the script waits for DataKit's batches); teardown +
  verify-empty PASS. By hand: findings join their span by `trace_id`.
- **Not covered**: DataKit's Kubernetes inputs (pod/container metrics), route B (OTLP straight to FlowPorts),
  the Python app.
- Day page: [day08.md](days/day08.md)

### Day 9: NetFlowScout on the wire, three views joined

- **Goal**: add NetFlowScout in the app pod's network namespace and join all three views.
- **Trainee steps**: `scripts/mm/chapter.sh 9` (applies `ch06`-`ch09`: + the NetFlowScout container in the app pod,
  needs `NET_RAW`, `NET_ADMIN`); `scripts/mm/probe.sh <marker>` (probe Job, dump,
  `join-kafka.py --trace-prefix 5eed<marker> --cef-run lab-<marker>`).
- **Checks**: check-clean; load-ramp (`CHAPTER=9`): per step requests = server spans = NetFlowScout wire events; probe
  joins `3/3` by `trace_id` (client, wire, span, finding), IP + source port finds the same wire row, the device line
  matches by IP + path + time; teardown + verify-empty.
- **Not covered**: keep-alive, NAT, proxies (IP + port is unique only because each probe request opens a new
  connection); NetFlowScout is a development-channel build.
- Day page: [day09.md](days/day09.md)

### Day 10: Load ramp and a broken broker

- **Goal**: step the load up and show nothing is lost or duplicated when the broker pod is deleted mid-run.
- **Trainee steps**: `scripts/mm/chapter.sh 10` (no new objects: the whole stack, same as `k8s/overlays/local`);
  `CHAPTER=10 scripts/mm/load-ramp.sh` (10 -> 100 -> 1000 lines/s); then `scripts/mm/broker-drill.sh`: a 50 lines/s
  run for 60 s with the Kafka pod deleted at +15 s; the StatefulSet brings it back on the same PVC.
- **Checks**: check-clean; load-ramp `sent = FlowPorts sent = Kafka records` at every step; broker-drill: no loss,
  `0 duplicates`, offsets contiguous across the restart; teardown + verify-empty PASS.
- **Not covered**: sustained load beyond a laptop, multi-partition ordering, the TrueWatch destination (optional; see
  the README for the compose version).
- Day page: [day10.md](days/day10.md)

---

## Week 3: the same lab on AWS (design)

**The trainee builds their own EKS cluster in their own AWS account, runs the lab, and deletes
everything. We only observe whether their hands are clean, read-only; we never build, fix or delete for them.**
Other people's resources in the same account are out of scope: not listed, not reported, not touched.

Rules for every AWS day:

- Region: the one the course names (`us-east-1` unless the cohort is told otherwise; `AWS_REGION` overrides it).
  Every AWS resource is `tw-mile-<trainee>-...` (the cluster of chapter 11 is `tw-mile-<trainee>-c11`) and tagged
  `Owner=<trainee>`,
  `Purpose=truewatch-lab-middle-mile`, `tw-poc=mile-week3`. Week 2's `mm-<trainee>` names stay inside Kubernetes.
- Smallest node group that runs the lab; delete the cluster the same day. A cluster left overnight is a FAIL of that
  day's verify-empty.
- Tools: the AWS layer (IAM roles, EKS cluster, managed node group, their deletion) is made with the aws CLI only,
  no eksctl, Terraform or CloudFormation; then `aws eks update-kubeconfig`, and everything inside the cluster is plain
  kubectl and kustomize, reusing the week-2 components with an `overlays/eks` (chapter 12). The cluster creator keeps
  admin through EKS access entries (`bootstrapClusterCreatorAdminPermissions=true`, authentication mode `API`); the
  `aws-auth` ConfigMap is not used.
- Week 4 (planned, owner 2026-12-04): the same week-3 material rebuilt with Terraform (the AWS layer as code, teardown =
  `terraform destroy`), after trainees have built each piece by hand with the aws CLI in week 3.
- check-clean and verify-empty on AWS (`scripts/aws/`) look for the prefix and tags across: EKS clusters, node groups,
  Auto Scaling groups, EC2 instances, EBS volumes, ENIs, NAT gateways, Elastic IPs, VPCs, internet gateways, security groups, launch
  templates, load balancers, CloudWatch log groups, CloudFormation stacks, S3 buckets, IAM roles and instance
  profiles, and from chapter 12 on ECR repositories and VPC flow logs (20 types). Resources the tools create without our tags (EKS control-plane ENIs, CNI ENIs, CSI volumes, Kubernetes
  load balancers) are found by the cluster name in their tags or description. `python3 scripts/aws/test/selftest.py`
  proves offline that each type FAILs on a leftover and PASSes on an account holding only other people's resources.
- Our observation uses only read/list calls filtered by that prefix and those tags.
- Cost per tag needs the `Owner` tag activated as a cost-allocation tag in the account. That is an account setting
  for the account's administrators to decide; until then, cost per step is estimated from instance hours.

### Day 11: An empty EKS cluster, up and down

- **Goal**: create an EKS cluster with tags, see it, delete it, and prove it gone before running anything on it.
- **Trainee steps**: `scripts/aws/check-credentials.sh`; `scripts/aws/check-clean.sh`; `scripts/aws/eks-updown.sh up`
  (aws CLI: two IAM roles, a launch template, the cluster and one t4g.small arm64 node in the account's default VPC
  public subnets, so no VPC, NAT gateway, Elastic IP or load balancer; tags on every resource; then
  `aws eks update-kubeconfig` into `.tools/run/aws-<you>/` and `kubectl get nodes`); `scripts/aws/eks-updown.sh down`;
  `scripts/aws/verify-empty.sh`.
- **Checks**: check-clean `RESULT PASS`; load-ramp: not applicable (record cluster create and delete time instead);
  verify-empty `RESULT PASS` with each resource type listed `PASS no <type> tagged Owner=<you>`.
- **Not covered**: networking beyond the account's default VPC; private clusters; accounts without a default VPC.
- Day page: [day11.md](days/day11.md)

### Day 12: The week-2 stack on EKS

- **Goal**: apply `k8s/overlays/eks` (EBS storage class, node architecture) and repeat the Day 9 story.
- **Trainee steps**: check-clean; `CHAPTER=12 scripts/aws/eks-updown.sh up` (2 x t4g.medium, EBS CSI add-on with its
  IAM role through EKS Pod Identity, four ECR repositories); `scripts/aws/eks-stack.sh images` (arm64 images to ECR);
  `scripts/aws/eks-stack.sh up`; `scripts/aws/eks-stack.sh probe c1`; the cluster stays for days 13-15. Day page has
  the details.
- **Checks**: probe joins `3/3` by `trace_id` in Kafka; load-ramp sent = Kafka offset at 10 and 100 events/s;
  verify-empty PASS (the EBS volume of the Kafka PVC is the usual leftover).
- **Not covered**: amd64 nodes unless the gap-list item is done (the binaries are pinned for arm64; Graviton nodes
  avoid the gap).
- Day page: [day12.md](days/day12.md)

### Day 13: TrueWatch as the second destination

- **Goal**: turn on the TrueWatch destination (a workspace the trainee may write test data to) and see the same
  records there, joined with DQL.
- **Trainee steps**: `TW_ENV_FILE=<path> scripts/aws/eks-stack.sh up --with-truewatch` (URL and token from an env
  file outside the repository); probe; follow `queries/README.md`; build one dashboard.
- **Checks**: Kafka end offset = FlowPorts `sent` per destination = TrueWatch rows for the run; findings arrive as
  security events whose `server_span_id` points at the span; teardown + verify-empty PASS (AWS side; the workspace
  rows stay by design).
- **Not covered**: console rendering of route-B spans; workspace data retention.
- Day page: [day13.md](days/day13.md)

### Day 14: AWS-native perimeter sources (optional)

- **Goal**: replace or complement the fictional CEF device with what AWS itself records: ALB access logs, VPC flow
  logs, or WAF logs.
- **Trainee steps**: enable one source on the trainee's own resources only; join one probe request to its record.
  Built: VPC flow logs on the trainee's node interfaces (`scripts/aws/c14-flowlogs.sh up`, `join <m>`): the probe
  runs on the other node, so the request crosses two interfaces and the flow record's source IP + port equals the
  client IP + port NetFlowScout saw. ALB and WAF need a load balancer in front of the vulnerable app and are not built.
- **Checks**: check-clean; load-ramp: requests sent = ALB log entries for the run (allow the delivery delay AWS
  documents); verify-empty also covers the log bucket and log groups.
- **Not covered**: account-wide or organisation-wide log collection.
- Day page: [day14.md](days/day14.md)

### Day 15: Load, cost, latency; then leave nothing behind

- **Goal**: load-ramp on EKS with cost and latency per step, then teardown and verify-empty observed by us.
- **Trainee steps**: `scripts/aws/eks-stack.sh ramp 10 100 1000` (per step: sent, FlowPorts sent, Kafka records,
  a `LATENCY` line = Kafka LogAppendTime minus the generator's `rt`, a `COST` line = step seconds x list-price cost per
  hour from `scripts/aws/cost.py`); `CHAPTER=12 scripts/aws/eks-updown.sh down`; verify-empty; write the day page.
- **Checks**: load-ramp per step `sent = Kafka offset` plus a cost and latency line; verify-empty `RESULT PASS`;
  our read-only observation the next morning finds nothing tagged `Owner=<you>`.
- **Not covered**: billed cost by tag (needs the cost-allocation tag); multi-AZ Kafka.
- Day page: [day15.md](days/day15.md)

---

## Appendix A: FlowPorts research findings (not part of the trainee path)

Observed with FlowPorts 0.5.6 in the compose version; FlowPorts is a closed binary, so these are observations, not
explanations. Full text in the [README](../README.md#known-behaviours-flowports-056).

- **A1. Socket source under Kafka back-pressure.** With one CEF line per TCP connection and the broker killed five
  times, the `socket` flow stopped counting received batches and did not resume during the drill; 825 lines never
  reached either destination and no drop/overflow/retry counter moved. The DataKit (HTTP) flow lost nothing.
  Mitigation: many lines per connection; compare FlowPorts `received` with the sender's own count.
- **A2. Updating a running socket flow did not install.** A pipeline-only change stayed at `partial_failure`; a new
  flow on another port installed at once.

Newer FlowPorts releases exist (0.5.18 on the downloads page, checked 2026-12-01); neither finding has been re-tested
on them.
