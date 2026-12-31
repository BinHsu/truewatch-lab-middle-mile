# Day 20: Load, cost, drift; then terraform destroy and leave nothing behind

Chapter 20 (week 4). Plan: [middle-mile-plan.md](../middle-mile-plan.md). Fill this page in at the end of the day.

## Goal, steps and checks

**Goal**: the Day 15 load ramp with cost and latency per step on the Terraform cluster; one drift exercise (change
something by hand, see `terraform plan` report it, put it back with code); then destroy in order and prove nothing is
left.

Every command runs with `TRAINEE=<you> AWS_PROFILE=<profile>` (and `EXPECT_ACCOUNT=<your 12-digit account id>` if you want Terraform to refuse any other account). Region `us-east-1` unless your cohort is told otherwise (`AWS_REGION`).

**Steps**:

1. `EKS_CH=17 scripts/aws/eks-stack.sh ramp 10 100 1000` (per step: the week-2 reconciliation, a `LATENCY` line and
   a `COST` line, as on Day 15).
2. Drift (needs chapter 19 still applied): in the AWS console, CloudWatch -> Log groups ->
   `tw-mile-<you>-c19-flowlogs` -> change the retention from 1 day to 3 days. Then `scripts/tf/tf.sh plan 19`: it
   ends `RESULT CHANGES plan c19 (exit 2)` and shows `retention_in_days = 3 -> 1`. `scripts/tf/tf.sh apply 19` puts
   it back; `plan 19` again -> `RESULT PASS plan c19: no changes`. Touch only your own log group.
3. Destroy, in this order (the script refuses `destroy 17` while 19 still holds resources):
   `scripts/tf/tf.sh destroy 19`, `TW_TF_ENV_FILE=<file> scripts/tf/tf.sh destroy 18`, `scripts/tf/tf.sh destroy 17`.
   No API key any more? Destroy 19 and 17 all the same: the cluster costs money, the monitor does not. The script warns
   and names the monitor; delete it in the console. If a destroy breaks off (expired AWS sign-in), sign in and run the
   same command again.
4. `TW_POC=mile-week4 scripts/aws/verify-empty.sh` -> `RESULT PASS`, one `PASS no <type>` line for each of the 20
   resource types.

**Checks**:

- load-ramp: `PASS step ...` at every rate, plus one `LATENCY` and one `COST` line per step.
- drift: `plan 19` exit 2 after the console change, exit 0 after `apply 19`.
- every `destroy` ends with `state c<NN> is empty`; verify-empty `RESULT PASS`; the next-morning read-only
  observation finds nothing tagged `Owner=<you>`.

**Not covered**: billed cost by tag (gap list row 9); drift in what Terraform does not manage (the Kafka volume, the
in-cluster objects: `verify-empty` and the week-2 checks cover those); `terraform import` of hand-made resources.

## Real run (2026-12-31, us-east-1)

| Rate | Sent = FlowPorts = Kafka | Latency p50 | p95 | max |
|---|---|---|---|---|
| 10 lines/s | 100 | 2 ms | 2 ms | 22 ms |
| 100 lines/s | 1,000 | 4 ms | 4 ms | 19 ms |
| 1,000 lines/s | 10,000 | 15 ms | 23 ms | 37 ms |

Drift: after the retention change `plan 19` showed `3 -> 1` and exit 2, and with it the role's inline policy as "known after
apply": Terraform writes it again because the log group it names is changing; the rights stay the same. After `apply 19`:
`RESULT PASS plan c19: no changes`.

Destroy: chapter 19 18 s, chapter 18 1 s, chapter 17 624 s (17 resources), each ending with an empty state.
After the last cluster of the day was gone, `verify-empty` ended `RESULT PASS`: 20 resource types, no `FAIL` line.

## What I learned today

Each item is something you can now do; tick it only when that day's `PASS` output shows it.

1. Run the load ramp on a Terraform-built cluster and record cost and latency per step.
2. Detect drift with `terraform plan -detailed-exitcode` and repair it from code.
3. Destroy in dependency order and prove it with verify-empty, not with the empty state alone.
4. Compare the week-3 and week-4 teardown: what did each one have to know that the other did not?

My notes (what surprised me, what I would do differently):

-

## What competitors call it

| TrueWatch concept | Datadog | Grafana / Prometheus / Loki / Tempo | Elastic | Splunk | OpenTelemetry |
|---|---|---|---|---|---|
| Terraform provider | [datadog provider](https://registry.terraform.io/providers/DataDog/datadog/latest/docs) | [grafana provider](https://registry.terraform.io/providers/grafana/grafana/latest/docs) | [elasticstack provider](https://registry.terraform.io/providers/elastic/elasticstack/latest/docs) | [signalfx provider (Observability Cloud)](https://registry.terraform.io/providers/splunk-terraform/signalfx/latest/docs) | — |
| Cost per tag | [Cloud Cost Management](https://docs.datadoghq.com/cloud_cost_management/) | — | — | — | — |
| Monitor | [Monitor](https://docs.datadoghq.com/monitors/) | [Grafana alert rule](https://grafana.com/docs/grafana/latest/alerting/fundamentals/alert-rules/); [Prometheus alerting rule](https://prometheus.io/docs/prometheus/latest/configuration/alerting_rules/) | [Kibana alerting rule](https://www.elastic.co/docs/explore-analyze/alerting/alerts) | [Detector](https://help.splunk.com/en/splunk-observability-cloud/create-alerts-detectors-and-service-level-objectives/create-alerts-and-detectors/create-detectors-to-trigger-alerts) | — |

Each name links to the vendor's own documentation page (checked 2026-12-01; the same links as the earlier day pages, not re-checked for week 4). The names are the nearest equivalent, not a feature-for-feature match. **—** means no equivalent page was found in that vendor's docs during that check; it is not a claim that none exists.
