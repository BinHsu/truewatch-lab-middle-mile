# Day 15: Load, cost, latency; then leave nothing behind

Chapter 15 (week 3). Plan: [middle-mile-plan.md](../middle-mile-plan.md). Fill this page in at the end of the day.

## Goal, steps and checks

**Goal**: run the load ramp on EKS with a cost line and a latency line per step, then delete everything and prove
it gone.

**Steps** (on the Day 12 cluster):

1. `scripts/aws/eks-stack.sh ramp 10 100 1000`. First it prints the cluster's cost per hour from list prices
   (`scripts/aws/cost.py`). Then each step prints:
   - the week-2 reconciliation: sent = FlowPorts sent = Kafka records of the step;
   - `LATENCY step ...`: p50, p95 and max of the time the broker stored the record (`LogAppendTime`) minus the
     generator's `rt`, so generator -> FlowPorts -> broker;
   - `COST step ...`: the seconds the step took, times that cost per hour.
2. `CHAPTER=12 scripts/aws/eks-updown.sh down`. In order, it deletes:
   - what lives inside the cluster: the namespace (so the CSI driver deletes the Kafka volume) and the StorageClass;
   - the chapter-14 flow logs, log group and role;
   - the node group and the cluster;
   - any leftover tagged volume;
   - the ECR repositories with their images;
   - the launch template and the three roles.
3. `scripts/aws/verify-empty.sh` -> `RESULT PASS`, one `PASS no <type>` line for each of the 20 resource types.

**Checks**:

- load-ramp: `PASS step ...` at every rate, plus one `LATENCY` and one `COST` line per step.
- verify-empty `RESULT PASS`. The next morning, our read-only observation finds nothing tagged `Owner=<you>`.

**Not covered**: billed cost by tag (it needs the cost-allocation tag, gap list row 9); data-out and CloudWatch Logs
charges, which are usage-priced and not in the per-hour figure; multi-AZ Kafka.

## Real run (2026-12-04, us-east-1)

- Cost per hour from list prices: `0.1818 USD/h` (EKS 0.1000, 2 x t4g.medium 0.0672, 2 x public IPv4 0.0100, gp3
  0.0046).
- `ramp 10 100 1000`: `100 = 100 = 100`, `1000 = 1000 = 1000`, `10000 = 10000 = 10000`, `RESULT PASS`. COST lines:
  71 s 0.00359 USD, 67 s 0.00338 USD, 68 s 0.00343 USD.
- **The LATENCY lines of that run printed `p50 0 ms p95 0 ms max 0 ms` for every step, and they measured nothing.**
  FlowPorts sets each Kafka record's CreateTime to the row time, which the pipeline takes from the CEF `rt`. One record
  read back: CreateTime `...883531`, row timestamp `...883531000000` ns. Latency needs a clock the pipeline does not
  copy, so on EKS the topic now uses `message.timestamp.type=LogAppendTime` (the broker's clock), and
  `scripts/mm/latency.py` refuses records that carry CreateTime instead of printing 0.
- `CHAPTER=12 eks-updown.sh down`: 681 s (namespace and volume, flow logs, log group, role, node group 564 s, cluster
  628 s, 4 ECR repositories, launch template, 3 roles). `verify-empty.sh`: `RESULT PASS`, 20 type lines.
- The cluster ran about 1 h 30 min, which is about 0.27 USD at list prices. That was inferred, not read from billing.

## Second run (2026-12-31), with the broker's clock

| Rate | Sent = FlowPorts = Kafka | Latency p50 | p95 | max |
|---|---|---|---|---|
| 10 lines/s | 100 | 2 ms | 3 ms | 23 ms |
| 100 lines/s | 1,000 | 4 ms | 7 ms | 23 ms |
| 1,000 lines/s | 10,000 | 15 ms | 24 ms | 43 ms |

COST lines: 65 s 0.00328, 66 s 0.00333, 68 s 0.00343 USD.

## What I learned today

Each item is something you can now do; tick it only when that day's `PASS` output shows it.

1. Run the load ramp on EKS and record per step: sent, Kafka offset, latency, node hours.
2. Estimate the cost of each step and say what it would be by tag once the tag is active.
3. Tear down and get `RESULT PASS verify-empty`; the next-morning observation finds nothing tagged with your name.
4. Write down one thing you would watch with a monitor if this ran in production.

My notes (what surprised me, what I would do differently):

-

## What competitors call it

| TrueWatch concept | Datadog | Grafana / Prometheus / Loki / Tempo | Elastic | Splunk | OpenTelemetry |
|---|---|---|---|---|---|
| Cost per tag | [Cloud Cost Management](https://docs.datadoghq.com/cloud_cost_management/) | — | — | — | — |
| Delivery state, retry and buffering toward a destination | — | — | [Logstash persistent queues](https://www.elastic.co/docs/reference/logstash/persistent-queues) | — | [Collector resiliency](https://opentelemetry.io/docs/collector/resiliency/) |
| Monitor | [Monitor](https://docs.datadoghq.com/monitors/) | [Grafana alert rule](https://grafana.com/docs/grafana/latest/alerting/fundamentals/alert-rules/); [Prometheus alerting rule](https://prometheus.io/docs/prometheus/latest/configuration/alerting_rules/) | [Kibana alerting rule](https://www.elastic.co/docs/explore-analyze/alerting/alerts) | [Detector](https://help.splunk.com/en/splunk-observability-cloud/create-alerts-detectors-and-service-level-objectives/create-alerts-and-detectors/create-detectors-to-trigger-alerts) | — |

Each name links to the vendor's own documentation page (checked 2026-12-01). The names are the nearest equivalent, not a feature-for-feature match. **—** means no equivalent page was found in that vendor's docs during that check; it is not a claim that none exists.
