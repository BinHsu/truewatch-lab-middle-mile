# Middle-mile lab: one attack, three views, one pipeline

This repository was called `truewatch-lab-flowports` until 31 December 2026; old links lead here.

A scripted probe attacks a small test app. Three witnesses record it:

- **in the app**: Beacon (Java or Python) reports SQL injection and path traversal findings, tied to the request span;
- **on the wire**: NetFlowScout captures each HTTP request, including the client's `traceparent` header;
- **at the perimeter**: a fictional security device sends one CEF line per request over syslog/TCP.

All three go through one FlowPorts instance, which parses each format once and delivers every record to two places:
TrueWatch and Kafka (`acks=all`). The three views are then joined: by `trace_id`, then by client IP + source port, then
by client IP + path + device time.

Everything here was written for the lab; the third-party software it uses is downloaded from its publishers and checked against pinned SHA-256 values, never
copied into this repository.

```
 probe ──HTTP──▶ app + Beacon ──OTLP──▶ DataKit 2.19.1 ──▶┐            ┌──▶ TrueWatch (DataWay)
   │                 ▲                                    │            │
   │       NetFlowScout (same netns) ─────────────────────┼─▶ FlowPorts┤
   │                                                      │   0.5.6    │
   └──CEF over TCP (one line per request) ───────────────▶┘            └──▶ Kafka 4.3.2 (acks=all)
```

## Course: chapters 1-20

This repository is also the entry point of a self-paced observability course, **chapters 1-20**. It is written for
new colleagues, customers and anyone curious. A chapter is one self-paced unit; if you take the course as a new hire,
do one per working day. Everything uses public information only: you bring **your own** TrueWatch workspace and, for
chapters 11-20, **your own** AWS account (about 0.12 to 0.18 USD per hour while a cluster is up). New here? Start with
[chapter 1 in the first-mile lab](https://github.com/BinHsu/truewatch-lab-first-mile/tree/v0.4.2#chapter-by-chapter-the-commands) and come back for chapter 6.
If something does not work, please tell us: open an [issue](https://github.com/BinHsu/truewatch-lab-middle-mile/issues) with what you did and what you saw.

Every chapter ends with the same three checks, each printing one `PASS ...` / `FAIL ...` line per item and a last
line `RESULT PASS <check>` or `RESULT FAIL <check> (<n> failing checks)`: **check-clean** before you start,
**load-ramp** (send in steps and reconcile the counts), and **teardown + verify-empty** at the end. Chapter 1 adds
**check-credentials**.

| Chapter | Where | Topic | Steps and checks | Day page |
|---|---|---|---|---|
| 1 | Docker Compose, first-mile lab | DataWay, the shortest path | [first-mile v0.4.2](https://github.com/BinHsu/truewatch-lab-first-mile/tree/v0.4.2#chapter-by-chapter-the-commands) (`scripts/check/check-credentials.sh` first) | [day01](docs/days/day01.md) |
| 2 | Docker Compose, first-mile lab | DataKit in front | [first-mile v0.4.2](https://github.com/BinHsu/truewatch-lab-first-mile/tree/v0.4.2#chapter-by-chapter-the-commands) | [day02](docs/days/day02.md) |
| 3 | Docker Compose, first-mile lab | DDTrace and StatsD | [first-mile v0.4.2](https://github.com/BinHsu/truewatch-lab-first-mile/tree/v0.4.2#chapter-by-chapter-the-commands) | [day03](docs/days/day03.md) |
| 4 | Docker Compose, first-mile lab | OpenTelemetry, and testing what you send | [first-mile v0.4.2](https://github.com/BinHsu/truewatch-lab-first-mile/tree/v0.4.2#chapter-by-chapter-the-commands) | [day04](docs/days/day04.md) |
| 5 | Docker Compose, first-mile lab | Monitor, alert, dashboard as code | [first-mile v0.4.2](https://github.com/BinHsu/truewatch-lab-first-mile/tree/v0.4.2#chapter-by-chapter-the-commands) | [day05](docs/days/day05.md) |
| 6 | Local Kubernetes (colima + k3s) | Namespace, Kafka, and clean hands | `scripts/mm/chapter.sh 6`, manifests `k8s/chapters/ch06` | [day06](docs/days/day06.md) |
| 7 | Local Kubernetes | FlowPorts as the pipe, CEF at the perimeter | `scripts/mm/chapter.sh 7`, `k8s/chapters/ch07` | [day07](docs/days/day07.md) |
| 8 | Local Kubernetes | The app, Beacon, and DataKit as a DaemonSet | `scripts/mm/chapter.sh 8`, `k8s/chapters/ch08` | [day08](docs/days/day08.md) |
| 9 | Local Kubernetes | NetFlowScout on the wire, three views joined | `scripts/mm/chapter.sh 9`, `k8s/chapters/ch09` | [day09](docs/days/day09.md) |
| 10 | Local Kubernetes | Load ramp and a broken broker | `scripts/mm/chapter.sh 10`, then `scripts/mm/broker-drill.sh` | [day10](docs/days/day10.md) |
| 11 | AWS (your account) | An empty EKS cluster, up and down | `scripts/aws/eks-updown.sh up` / `down` | [day11](docs/days/day11.md) |
| 12 | AWS | The week-2 stack on EKS | `CHAPTER=12 scripts/aws/eks-updown.sh up`, then `scripts/aws/eks-stack.sh` | [day12](docs/days/day12.md) |
| 13 | AWS | TrueWatch as the second destination | `scripts/aws/eks-stack.sh up --with-truewatch` | [day13](docs/days/day13.md) |
| 14 | AWS | AWS-native perimeter sources (optional) | `scripts/aws/c14-flowlogs.sh` | [day14](docs/days/day14.md) |
| 15 | AWS | Load, cost, latency; then leave nothing behind | `scripts/aws/eks-stack.sh ramp`, then `CHAPTER=12 scripts/aws/eks-updown.sh down` | [day15](docs/days/day15.md) |
| 16 | AWS, Terraform | An empty EKS cluster as code, up and down | `scripts/tf/tf.sh apply 16`, `terraform/ch16` | [day16](docs/days/day16.md) |
| 17 | AWS, Terraform | The week-2 stack on a cluster made by Terraform | `terraform/ch17`, then `EKS_CH=17 scripts/aws/eks-stack.sh` | [day17](docs/days/day17.md) |
| 18 | AWS, Terraform | TrueWatch as the second destination, and a monitor as code | `terraform/ch18` (TrueWatch provider) | [day18](docs/days/day18.md) |
| 19 | AWS, Terraform | Flow logs as code (optional) | `terraform/ch19` | [day19](docs/days/day19.md) |
| 20 | AWS, Terraform | Load, cost, drift; then terraform destroy and leave nothing behind | `scripts/tf/tf.sh destroy 19/18/17`, then `verify-empty.sh` | [day20](docs/days/day20.md) |

Chapters 1-5 live in the first-mile lab, which has its own copies of the checks (`scripts/check/` in
[v0.4.2](https://github.com/BinHsu/truewatch-lab-first-mile/tree/v0.4.2)); its course table links back here. The full plan, with goals, expected output and what each chapter
does not cover: [docs/middle-mile-plan.md](docs/middle-mile-plan.md). Chapters 16-20 (week 4) repeat chapters
11-15 with the AWS layer written as Terraform, after you have built each piece by hand with the aws CLI; the day pages from 11
on show what a real run printed, so you can compare.

**What you need for chapters 6-10**: the machine, Docker and tools in [What you need](#what-you-need) below, plus
[colima](https://github.com/abiosoft/colima) for the local k3s cluster. kubectl comes
pinned by SHA-256 from `scripts/mm/fetch-kubectl.sh`. A TrueWatch workspace is optional in chapters 6-10 (Kafka is the
destination by default) and needed again in chapters 13 and 18; a [Free Plan](https://docs.truewatch.com/plans/trail/)
workspace is enough (it keeps data for 7 days).

- The scripts of chapters 6-10, 12-15 and 17-20 run on arm64 only ([gap list](docs/gap-list.md) row 6). On another computer
  they say so in one line at the start and stop. Chapters 1-5 do not have this limit.
- **A network that inspects TLS** (many company laptops): the VM does not know your organisation's root CA, and image
  pulls fail with a certificate error. Save that CA as a PEM file and start with
  `MM_EXTRA_CA_PEM=<file> scripts/mm/cluster-up.sh`; it is trusted inside this VM only.
- **Names do not resolve in the VM** (`lookup ... i/o timeout`, seen once after a long pause): let it ask your computer:
  `colima ssh -p mm-local -- sudo sh -c 'echo "nameserver 192.168.5.2" > /etc/resolv.conf'`.

**What you need for chapters 11-20**: the laptop of chapters 6-10 (it builds the images), the
[aws CLI](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html) v2, and an AWS account in which
you may create IAM roles, EKS clusters, ECR repositories and VPC flow logs, with its default VPC in place. Chapters 16-20
also need [Terraform](https://developer.hashicorp.com/terraform/install) 1.15 or later. Before chapter 11:

```bash
scripts/mm/fetch-kubectl.sh && scripts/fetch-vendor.sh                    # if this is a fresh clone
export TRAINEE=you AWS_PROFILE=your-profile AWS_REGION=us-east-1
export AWS_CLI_PIN=$(aws --version | cut -d' ' -f1 | cut -d/ -f2)         # the scripts were run with 2.37.5
scripts/aws/check-credentials.sh                                          # shows which account you are in
```

One chapter on the laptop (`TRAINEE` = lowercase letters and digits; every object is in namespace `mm-<you>` and
labelled `Owner=<you>`):

```bash
scripts/fetch-vendor.sh                              # once: third-party pieces, hash-checked
scripts/mm/cluster-up.sh                             # once per session: colima profile mm-local with k3s
export TRAINEE=you
scripts/mm/check-clean.sh                            # RESULT PASS check-clean
scripts/mm/chapter.sh 8                              # applies chapters 6, 7, 8 in order, each on top of the last
CHAPTER=8 scripts/mm/load-ramp.sh                    # RESULT PASS load-ramp chapter 8 ...
scripts/mm/teardown.sh && scripts/mm/verify-empty.sh # RESULT PASS verify-empty
```

The compose version below is the same story in one go; it is where the counts in
[What we measured](#what-we-measured-2026-11-19-this-setup) come from.

## What you need

| | |
|---|---|
| Docker | Docker Engine with Compose v2.24 or later (`env_file` with `required: false`). |
| colima | If `colima start` refuses because `kubectl` is missing (a profile with Kubernetes enabled), install `kubectl`, use a profile without Kubernetes, or start the VM directly with `LIMA_HOME=$HOME/.colima/_lima limactl start colima-<profile>` (what we did; without `LIMA_HOME`, `limactl` does not see colima's VMs) and `export DOCKER_HOST=unix://$HOME/.colima/<profile>/docker.sock` in every shell you use: the scripts call `docker compose` too. Stop it afterwards with `LIMA_HOME=$HOME/.colima/_lima limactl stop colima-<profile>`. The compose version does not use Kubernetes; chapters 6-10 do (`scripts/mm/cluster-up.sh`). |
| Tools on the host | `curl`, `python3` (3.9+), `sha256sum` or `shasum`. |
| TrueWatch | A workspace you may write test data to. Console: **Integrations > FlowPorts** shows the DataWay address and the workspace token. A full run writes a few thousand rows. |

The scripts run linux/arm64 containers; the download hashes and the Python lock are arm64.

## Versions

| Component | Version | Where it comes from | Pinned by |
|---|---|---|---|
| FlowPorts | 0.5.6 (binary `collectway`) | [flowport.pages.dev downloads](https://flowport.pages.dev/en/downloads/) | tarball `cfc9c798652e4c080fc859246602e83246da50a7b754f23ae8f79e6327f0c868` |
| NetFlowScout | 0.3.0-dev-20261019-arm64-ba165ef4-r2 (development channel) | [netflowscout-downloads.pages.dev](https://netflowscout-downloads.pages.dev/releases.json) | package `dadd5fefc9844b41600e321e9f08bc40a8d0943c737bfe81f29e6ff7fef95068` (three parts) |
| Beacon Java agent | 1.3.4 | [GitHub release](https://github.com/beacon-observability/beacon-java/releases/tag/v1.3.4) | `c23a7c79b01cc45c3046198a0d8a9ed2bf9b8b4aca74a893f69ef1b59e15b2d1` |
| Beacon Python | `beacon-otel` 1.2.7 | PyPI | hash-pinned lock, `app/python/requirements.txt` |
| DataKit | 2.19.1 | `pubrepo.truewatch.com/truewatch/datakit` | `sha256:e409a78f25b92a8b533db7ed798f4f500f70a690f35039d5771bf7159c58955e` |
| Kafka | 4.3.2 (single node, KRaft) | `apache/kafka` | `sha256:852a0d49fc4e656b022e7f23785411802c9a088c78a7c5e39f33969de9c227a7` |
| Base images | `ubuntu:24.04`, `python:3.12.7-slim`, `eclipse-temurin:17.0.11_9-jdk` | Docker Hub | digests in `compose.yaml` and the Dockerfiles |

FlowPorts and NetFlowScout come as prebuilt binaries; the source of the programs themselves is not published (the NetFlowScout
package holds source for some parts). The NetFlowScout package has an Apache 2.0 licence text and the licences of the parts it
uses, the FlowPorts package a list of third-party notices; read them, and their publishers' terms, before you use them. If only the NetFlowScout download fails, chapters 6-8 work without it
(`scripts/fetch-vendor.sh netflowscout` tries it again).

## Run it

```bash
# 1. Third-party pieces, hash-checked (refuses any mismatch)
scripts/fetch-vendor.sh

# 2. Settings and a CA bundle for FlowPorts' HTTPS connection to DataWay
cp .env.example .env               # set DATAWAY_URL and DATAWAY_TOKEN
cp /etc/ssl/cert.pem certs/ca-bundle.pem    # macOS; see certs/README.md for Linux

# 3. Kafka, the topic, FlowPorts; then configure FlowPorts (destinations, four flows, publish, start)
docker compose up -d kafka kafka-init flowports
python3 scripts/flowports-setup.py

# 4. DataKit, the app (Java by default) and NetFlowScout. --no-deps leaves FlowPorts alone: it keeps the setup of step 3 in
#    memory, and on a machine without the images it would otherwise be recreated, empty
docker compose up -d --build --no-deps datakit app nfs

# 5. The probe: 3 requests (benign; SQL injection with a sqlmap user agent and a JNDI header; JNDI in a parameter).
#    ROUTE here is the probe marker: two hex characters written into every trace id (5eed<marker>...) and CEF run
#    name (lab-<marker>). It is not the ROUTE in .env, which picks the app's route.
mkdir -p out && docker compose run --rm -e ROUTE=a1 client | tee out/probe-a1.txt
```

Give TrueWatch a minute or two to show the rows, then follow `queries/README.md`. The same records are in Kafka (wait
about 30 s after the probe before `count-check.py`: DataKit sends in batches, and an early run can read the topic
before the last points arrive):

```bash
scripts/kafka-dump.sh
python3 scripts/join-kafka.py out/kafka-dump.txt --trace-prefix 5eeda1 --cef-run lab-a1
python3 scripts/kafka-check.py out/kafka-dump.txt
python3 scripts/count-check.py
```

The FlowPorts management UI is on http://127.0.0.1:18080 (the admin password is in `.lab/admin.json`).

### Python instead of Java, route B instead of route A

Set `APP_LANG=python` and/or `ROUTE=b` in `.env`, then `docker compose up -d --build --force-recreate app nfs`.
NetFlowScout lives in the app's network namespace, so recreate both together. The Python image installs its wheels from
PyPI with `--require-hashes`, so the build needs PyPI access. Give each probe run a new marker, e.g.
`docker compose run --rm -e ROUTE=b1 client`, and pass the same marker to `join-kafka.py` (`--trace-prefix 5eedb1
--cef-run lab-b1`).

- **Route A** (default): app → DataKit 2.19.1 → FlowPorts `datakit` source. Beacon findings arrive in TrueWatch as
  **security events** (`E::`, `df_source = beacon_security`) whose `server_span_id` points at the request span, and
  spans arrive as full APM rows (`resource`, `status`, `span_type`).
- **Route B**: app → FlowPorts `opentelemetry` source directly. Findings arrive as **logs** (`L::otel_log`,
  `event.name = beacon.security.finding`), and spans lack the APM columns. `python3 scripts/flowports-setup.py
  --map-direct-spans` adds a five-statement tracing pipeline that fills them in (`flowports/pipelines/spans-direct.p`).

### Kafka-down drill

```bash
scripts/drill.sh          # 240 requests at 1/s; Kafka stopped at +60 s, started at +180 s; about 7 minutes
scripts/kafka-dump.sh && python3 scripts/kafka-check.py out/kafka-dump.txt --drill lab-d1
```

## What we measured (2026-11-19, this setup)

| Check | Result |
|---|---|
| Route A, Java and Python | 7/7 (Java) and 5/5 (Python) findings are `E::` security events; each one's `server_span_id` is a span with the same `trace_id` |
| Route B, Java and Python | the same findings as `L::otel_log` rows with `trace_id`/`span_id` equal to their span; 0 `E::` rows |
| Join | 3/3 story requests per route: `trace_id` links client, wire, span and finding; IP + source port finds the same wire row as `trace_id`; the device line matches by IP + path + time |
| Count | topic offsets 0–1114, contiguous: **1115 records** in Kafka and **1115 rows** in TrueWatch, equal per flow and per category. In a smaller earlier run, FlowPorts' `sent` counter per destination matched the receiver (37 = 37) |
| Kafka stopped for 1 min 59 s | TrueWatch branch stayed `normal`; Kafka branch went `retrying` → `unhealthy`, peaked at 145 pending, caught up 31–34 s after Kafka returned. 240/240 per signal on both sides, 0 duplicates, 0 drops |
| Broker killed (SIGKILL) 7 times under load | 0 duplicates in Kafka and TrueWatch |
| This repository, end to end, with the TrueWatch destination (route A, Java then Python) | story probe joined 3/3 per app in TrueWatch and in Kafka (trace id; IP + source port; device line by IP + path); device row time equal to `rt` 6/6; Kafka end offset = FlowPorts `sent` per destination = TrueWatch rows: **37 = 37 = 37**, equal per flow. Then the drill (Python app): 240/240 CEF lines in Kafka and in TrueWatch, 0 duplicates; 999 records = 999 `sent` to each destination; TrueWatch 995 `L`/`T`/`E` rows = 995 such records, and 2 `CO` objects = 2 object names (4 SBOM records) |
| This repository, end to end (Java app, `--kafka-only`) | story probe joined 3/3 on route A and on route B; device row time equal to `rt`; Kafka end offset = FlowPorts `sent` (22 = 22); drill 240/240 CEF lines in Kafka, 0 duplicates, offsets contiguous |

## Things to know

- **Do not paste DataKit's log anywhere.** DataKit logs its full `ENV_DATAWAY` URL, and here that URL contains the
  FlowPorts source token. The same goes for `.lab/` and `.env`.
- DataKit behind FlowPorts logs 404s for its non-write calls (remote config pull, NTP, usage trace) and carries on;
  FlowPorts does not provide those endpoints.
- **Device time.** `default_time(cef_rt)` alone converts the field but leaves the row at FlowPorts receive time.
  `cef.p` renames the converted value to `time`, which makes the row time the device's `rt`.
- **Kafka `CreateTime` is the point's own time**, set by FlowPorts as the producer timestamp. An outage does not show up
  as a gap in it; use FlowPorts delivery state (`/api/v1/flows/<id>/delivery`) instead.
- **FlowPorts sets `source` to the source type**: `socket`, `netflowscout`, `otel_log`.
- **NetFlowScout records trace context, paths and headers only when asked**: `http.request_events`, `http.headers` and
  `privacy.raw_fields` in `netflowscout/netflowscout.json`. Its `http_path` excludes the query string.
- **Lab-tight joins.** Each probe request opens a new TCP connection, so IP + source port is unique here. Keep-alive,
  NAT and proxies were not tested; there the port is shared or rewritten.
- The probe stamps the CEF `rt` with its own send time, so device-to-span gaps measure the generator, not a device.

## Known behaviours (FlowPorts 0.5.6)

- **Socket source under Kafka back-pressure.** In one drill (broker killed 5 times, 4–6 s each, about 12 s apart, with
  one CEF line per TCP connection, 5 lines per request), the `socket` flow stopped counting received batches three
  seconds after the fourth kill and did not resume during the drill. The sender kept sending without a socket error;
  825 lines (requests 436–600) never reached Kafka or TrueWatch, and no drop, overflow or retry-exhausted counter moved.
  The DataKit (HTTP) flow in the same window lost nothing. Our reading, not confirmed: each one-line connection becomes
  its own batch, the Kafka branch's queue (166 batches) filled while retrying, and the socket source was back-pressured
  while the kernel kept accepting connections. Mitigation: send many lines per connection, and compare FlowPorts'
  `received` with the sender's own count rather than relying on the drop counters.
- **Updating a running `socket` flow did not install.** A pipeline-only change to a running socket flow stayed at
  `partial_failure` ("Configuration installation or Source startup failed"), and the worker kept running the previous
  revision, even after stop/start. A new flow with the same pipeline on another port installed at once. Our reading:
  the new revision cannot bind the port the old one still holds.

## Clean up

```bash
docker compose --profile tools down --volumes
docker image rm flowports-lab/app-java:local flowports-lab/app-python:local 2>/dev/null
rm -rf .lab out
```

The pulled images (Kafka, DataKit, base images) stay until you remove them.

## Not covered

amd64; keep-alive, NAT and load; multi-partition topics; the native FlowPorts `syslog` source; how the console's
security-event and APM views render route-B spans.
