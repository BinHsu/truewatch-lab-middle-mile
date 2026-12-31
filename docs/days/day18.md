# Day 18: TrueWatch as the second destination, and a monitor as code

Chapter 18 (week 4). Plan: [middle-mile-plan.md](../middle-mile-plan.md). Fill this page in at the end of the day.

## Goal, steps and checks

**Goal**: the Day 13 TrueWatch destination on the chapter-17 cluster, and one TrueWatch monitor kept as Terraform code
(`terraform/ch18`, the same TrueWatch provider as first-mile chapter 5) that fires when a Beacon finding arrives.

**Steps**:

1. `TW_ENV_FILE=<path> EKS_CH=17 scripts/aws/eks-stack.sh up --with-truewatch` (URL and DataWay token from a file
   outside the repository, as on Day 13); `EKS_CH=17 scripts/aws/eks-stack.sh probe c2`; follow
   `queries/README.md`.
2. Monitor as code: put `TRUEWATCH_ACCESS_TOKEN=<API key secret>` and
   `TF_VAR_truewatch_end_point=https://<site>-openapi.truewatch.com` in a second file outside the repository, then
   `TW_TF_ENV_FILE=<that file> scripts/tf/tf.sh init 18`, `plan 18`, `apply 18`.
   No API key that the Open API accepts (possible on the Free Plan)? Create the same monitor by hand in the console: title
   `[tw-mile-<you>-c18] Beacon finding arrived`, query `` E::re(`.*`):(count(`*`)) { df_source = 'beacon_security' } ``,
   every minute over the last 5 minutes, critical when `>= 1`; read `terraform/ch18/main.tf` next to it, skip `init 18` to
   `destroy 18`, and delete the monitor by hand on Day 20. If something on the free account
   does not work, please tell us: open an [issue](https://github.com/BinHsu/truewatch-lab-middle-mile/issues) with what you
   did and what you saw (never a key or token).
3. Probe once more (`probe c3`) and find the monitor's event in the console (title
   `[tw-mile-<you>-c18] Beacon finding arrived`).
4. `TW_TF_ENV_FILE=<that file> scripts/tf/tf.sh destroy 18` before the end of Day 20.

**Checks**:

- Kafka end offset = FlowPorts `sent` per destination = TrueWatch rows for the run (as Day 13).
- The monitor exists with that title after `apply 18` and is gone after `destroy 18`
  (`scripts/tf/tf.sh state 18` prints nothing).
- AWS side: unchanged, torn down on Day 20.

**Not covered**: an alert policy and email (first-mile chapter 5 has them); a generated metric as code (the provider
has no resource for it; that step stays in the console); workspace data retention.

## Real run (2026-12-31, us-east-1)

After `up --with-truewatch` and one probe, Kafka = workspace, per flow and kind: 22 = 22. Three of the 6 spans showed only
after about two minutes. `plan 18`: 1 to add; `apply 18` 1 s; the monitor's critical event came within a minute or two
of the finding.

If you still have a dashboard with the tag `terraform` from chapter 5: a tag belongs to the kind of object that used it
first, so this monitor has its own tags (`400 ft.TagScopeMismatch` otherwise).

## What I learned today

Each item is something you can now do; tick it only when that day's `PASS` output shows it.

1. Keep a monitor in code next to the infrastructure it watches, and remove it with the same tool.
2. Join a Beacon finding to its span with DQL (Day 13) and see the monitor fire on it.
3. Say which secrets the step needs and where they live: in files outside the repository; the provider token is not written to the Terraform state.

My notes (what surprised me, what I would do differently):

-

## What competitors call it

| TrueWatch concept | Datadog | Grafana / Prometheus / Loki / Tempo | Elastic | Splunk | OpenTelemetry |
|---|---|---|---|---|---|
| Terraform provider | [datadog provider](https://registry.terraform.io/providers/DataDog/datadog/latest/docs) | [grafana provider](https://registry.terraform.io/providers/grafana/grafana/latest/docs) | [elasticstack provider](https://registry.terraform.io/providers/elastic/elasticstack/latest/docs) | [signalfx provider (Observability Cloud)](https://registry.terraform.io/providers/splunk-terraform/signalfx/latest/docs) | — |
| Monitor | [Monitor](https://docs.datadoghq.com/monitors/) | [Grafana alert rule](https://grafana.com/docs/grafana/latest/alerting/fundamentals/alert-rules/); [Prometheus alerting rule](https://prometheus.io/docs/prometheus/latest/configuration/alerting_rules/) | [Kibana alerting rule](https://www.elastic.co/docs/explore-analyze/alerting/alerts) | [Detector](https://help.splunk.com/en/splunk-observability-cloud/create-alerts-detectors-and-service-level-objectives/create-alerts-and-detectors/create-detectors-to-trigger-alerts) | — |
| Security events from an in-app agent (Beacon findings, `E::`) | [App and API Protection](https://docs.datadoghq.com/security/application_security/) | — | [Elastic Security (SIEM side, not in-app)](https://www.elastic.co/docs/solutions/security) | [Enterprise Security (SIEM side, not in-app)](https://help.splunk.com/en/splunk-enterprise-security-8) | — |
| DQL (query language) | [Search syntax](https://docs.datadoghq.com/logs/explorer/search_syntax/) | [PromQL](https://prometheus.io/docs/prometheus/latest/querying/basics/); [LogQL](https://grafana.com/docs/loki/latest/query/); [TraceQL](https://grafana.com/docs/tempo/latest/traceql/) | [ES|QL](https://www.elastic.co/docs/reference/query-languages/esql) | [SPL](https://help.splunk.com/en/splunk-enterprise/search/search-manual/10.6/search-overview/get-started-with-search) | — |

Each name links to the vendor's own documentation page (checked 2026-12-01; the same links as the earlier day pages, not re-checked for week 4). The names are the nearest equivalent, not a feature-for-feature match. **—** means no equivalent page was found in that vendor's docs during that check; it is not a claim that none exists.
