# Day 15: Load, cost, latency; then leave nothing behind

Chapter 15 (week 3). Goal, steps and checks: [the plan](../middle-mile-plan.md). Fill this page in at the end of the day.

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
