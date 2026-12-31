# Day 5: Monitor, alert, dashboard as code

Chapter 5 (week 1). Commands, in order: the first-mile lab, [Chapter by chapter](https://github.com/BinHsu/truewatch-lab-first-mile/tree/v0.4.2#chapter-by-chapter-the-commands); goal and mapping: [the plan](../middle-mile-plan.md). Fill this page in at the end of the day.

## What I learned today

Each item is something you can now do; tick it only when that day's `PASS` output shows it.

1. Build monitor -> alert policy -> email -> dashboard with `terraform apply`.
2. Fire the monitor on purpose and receive one email; the critical event repeats each minute for about 5 minutes.
3. Remove it all with `terraform destroy` and show `terraform state list` empty.
4. Turn a log count into a generated metric, put a monitor on it, and show `RESULT PASS gm-count`.
5. Ask the workspace a read-only question through MCP (optional part).

My notes (what surprised me, what I would do differently):

-

## What competitors call it

| TrueWatch concept | Datadog | Grafana / Prometheus / Loki / Tempo | Elastic | Splunk | OpenTelemetry |
|---|---|---|---|---|---|
| Monitor | [Monitor](https://docs.datadoghq.com/monitors/) | [Grafana alert rule](https://grafana.com/docs/grafana/latest/alerting/fundamentals/alert-rules/); [Prometheus alerting rule](https://prometheus.io/docs/prometheus/latest/configuration/alerting_rules/) | [Kibana alerting rule](https://www.elastic.co/docs/explore-analyze/alerting/alerts) | [Detector](https://help.splunk.com/en/splunk-observability-cloud/create-alerts-detectors-and-service-level-objectives/create-alerts-and-detectors/create-detectors-to-trigger-alerts) | — |
| Alert policy + notification target | [Monitor notifications](https://docs.datadoghq.com/monitors/notify/) | [Contact point](https://grafana.com/docs/grafana/latest/alerting/fundamentals/notifications/contact-points/) | [Kibana connector](https://www.elastic.co/docs/reference/kibana/connectors-kibana) | — | — |
| Dashboard | [Dashboard](https://docs.datadoghq.com/dashboards/) | [Grafana dashboard](https://grafana.com/docs/grafana/latest/visualizations/dashboards/) | [Kibana dashboard](https://www.elastic.co/docs/explore-analyze/dashboards) | [Dashboard (Observability Cloud)](https://help.splunk.com/en/splunk-observability-cloud/create-dashboards-and-charts/create-dashboards) | — |
| Terraform provider | [datadog provider](https://registry.terraform.io/providers/DataDog/datadog/latest/docs) | [grafana provider](https://registry.terraform.io/providers/grafana/grafana/latest/docs) | [elasticstack provider](https://registry.terraform.io/providers/elastic/elasticstack/latest/docs) | [signalfx provider (Observability Cloud)](https://registry.terraform.io/providers/splunk-terraform/signalfx/latest/docs) | — |
| MCP server for queries | [Datadog MCP Server](https://docs.datadoghq.com/mcp_server/) | [mcp-grafana](https://github.com/grafana/mcp-grafana) | [mcp-server-elasticsearch](https://github.com/elastic/mcp-server-elasticsearch) | — | — |

Each name links to the vendor's own documentation page (checked 2026-12-01). The names are the nearest equivalent, not a feature-for-feature match. **—** means no equivalent page was found in that vendor's docs during that check; it is not a claim that none exists.
