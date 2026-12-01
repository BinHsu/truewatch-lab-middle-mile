# Day 13: TrueWatch as the second destination

Chapter 13 (week 3). Goal, steps and checks: [the plan](../middle-mile-plan.md). Fill this page in at the end of the day.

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
