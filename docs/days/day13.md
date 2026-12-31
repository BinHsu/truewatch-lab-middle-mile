# Day 13: TrueWatch as the second destination

Chapter 13 (week 3). Plan: [middle-mile-plan.md](../middle-mile-plan.md). Fill this page in at the end of the day.

## Goal, steps and checks

**Goal**: FlowPorts delivers every record to Kafka and to a TrueWatch workspace. You see the same records in both
places and join them with DQL.

**Steps** (on the Day 12 cluster):

1. Have a workspace you may write test data to (Free Plan is enough: only the DataWay token is needed), and an env file outside this repository with `DATAWAY_URL` and the
   workspace's DataWay token. The token goes under `DATAWAY_TOKEN`, or set `TW_TOKEN_VAR` to the name your file uses.
   The value only reaches the FlowPorts admin API through the port-forward. It is never printed, and it is not kept
   as a Kubernetes Secret.
2. `TW_ENV_FILE=<path> scripts/aws/eks-stack.sh up --with-truewatch`. FlowPorts keeps its configuration in memory,
   so this reconfigures it with both destinations.
3. `scripts/aws/eks-stack.sh probe c2`, then follow `queries/README.md` with trace prefix `5eedc2` and build one
   dashboard.

**Checks**:

- Kafka end offset = FlowPorts `sent` per destination = TrueWatch rows for the run (`queries/README.md` count queries).
- The finding arrives as a security event whose `server_span_id` points at the span.
- Teardown on Day 15. The workspace rows stay by design and are not part of verify-empty.

**Not covered**: console rendering of route-B spans; workspace retention.

## Real run (2026-12-04, us-east-1)

- The first `up --with-truewatch` on the chapter-12 FlowPorts failed with `flow lab-cef is not running ...
  partial_failure`. FlowPorts 0.5.6 does not install an update of a running socket flow. `up` now restarts FlowPorts
  empty when it was configured before, then restarts DataKit and the app so they read the new source tokens.
- The next run delivered nothing to TrueWatch. FlowPorts' delivery view showed `code: tls_error` for every batch,
  because the bare FlowPorts image has no CA store. `images` now copies a public CA bundle into the image.
- After both fixes, probe with a fresh marker: `PASS join 3/3`. FlowPorts `sent`, Kafka vs TrueWatch: lab-cef 3 = 3,
  lab-nfs 6 = 6, lab-dk 17 = 17. The workspace count queries for the last 30 minutes returned `L::` lab-cef 3,
  lab-nfs 6, lab-dk 4, `T::` lab-dk 6, `E::` lab-dk 2, `CO::` lab-dk 1 object. So lab-cef and lab-nfs match exactly.
  For lab-dk, L + T + E = 12 rows plus 1 object, out of 17 records sent; per `queries/README.md`, `CO::` keeps one
  row per object, which is the expected reason for the difference. It was not reconciled record by record.
- Rerunning a probe with a marker you already used reused the finished Job and passed on the old output. That is
  fixed now (the Job is deleted before it is applied).

## Second run (2026-12-31)

`up --with-truewatch` on the running chapter-12 cluster went through in one go. Everything Kafka got after it was in the
workspace, per flow and kind: 22 = 22 (`lab-cef` 3 logs, `lab-nfs` 6 logs, `lab-dk` 4 logs, 6 spans, 2 findings, 1 object).
Spans can take two minutes to show: count again before you call a row lost.

## What I learned today

Each item is something you can now do; tick it only when that day's `PASS` output shows it.

1. Turn on the TrueWatch destination and reconcile Kafka offset = FlowPorts `sent` per destination = TrueWatch rows.
2. Write the DQL that joins a finding to its span by `server_span_id`.
3. Build one dashboard that shows the run.
4. Say which data stays after teardown (workspace rows) and why that is expected.

My notes (what surprised me, what I would do differently):

-

## What competitors call it

| TrueWatch concept | Datadog | Grafana / Prometheus / Loki / Tempo | Elastic | Splunk | OpenTelemetry |
|---|---|---|---|---|---|
| DQL (query language) | [Search syntax](https://docs.datadoghq.com/logs/explorer/search_syntax/) | [PromQL](https://prometheus.io/docs/prometheus/latest/querying/basics/); [LogQL](https://grafana.com/docs/loki/latest/query/); [TraceQL](https://grafana.com/docs/tempo/latest/traceql/) | [ES|QL](https://www.elastic.co/docs/reference/query-languages/esql) | [SPL](https://help.splunk.com/en/splunk-enterprise/search/search-manual/10.6/search-overview/get-started-with-search) | — |
| Dashboard | [Dashboard](https://docs.datadoghq.com/dashboards/) | [Grafana dashboard](https://grafana.com/docs/grafana/latest/visualizations/dashboards/) | [Kibana dashboard](https://www.elastic.co/docs/explore-analyze/dashboards) | [Dashboard (Observability Cloud)](https://help.splunk.com/en/splunk-observability-cloud/create-dashboards-and-charts/create-dashboards) | — |
| Security events from an in-app agent (Beacon findings, `E::`) | [App and API Protection](https://docs.datadoghq.com/security/application_security/) | — | [Elastic Security (SIEM side, not in-app)](https://www.elastic.co/docs/solutions/security) | [Enterprise Security (SIEM side, not in-app)](https://help.splunk.com/en/splunk-enterprise-security-8) | — |

Each name links to the vendor's own documentation page (checked 2026-12-01). The names are the nearest equivalent, not a feature-for-feature match. **—** means no equivalent page was found in that vendor's docs during that check; it is not a claim that none exists.
