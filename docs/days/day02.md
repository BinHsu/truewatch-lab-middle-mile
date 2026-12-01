# Day 2: DataKit in front

Week 1. Goal, steps and checks: [the plan](../middle-mile-plan.md). Fill this page in at the end of the day.

## What I learned today

Each item is something you can now do; tick it only when that day's `PASS` output shows it.

1. Start a local DataKit and send line protocol to its write API instead of to DataWay.
2. Name what DataKit adds on the way (host tags, batching) by comparing a Day 1 row with a Day 2 row.
3. Explain why a row can appear later through DataKit than straight to DataWay (batching).
4. Leave no container and no volume behind (`docker volume ls` shows none of the project).

My notes (what surprised me, what I would do differently):

-

## What competitors call it

| TrueWatch concept | Datadog | Grafana / Prometheus / Loki / Tempo | Elastic | Splunk | OpenTelemetry |
|---|---|---|---|---|---|
| DataKit (agent on the host) | [Datadog Agent](https://docs.datadoghq.com/agent/) | [Grafana Alloy](https://grafana.com/docs/alloy/latest/) | [Elastic Agent](https://www.elastic.co/docs/reference/fleet) | [Universal Forwarder](https://help.splunk.com/en/splunk-cloud-platform/forward-and-process-data/universal-forwarder-manual/10.6/about-the-universal-forwarder/about-the-universal-forwarder); [Splunk Distribution of the OpenTelemetry Collector](https://help.splunk.com/en/splunk-observability-cloud/manage-data/splunk-distribution-of-the-opentelemetry-collector/get-started-with-the-splunk-distribution-of-the-opentelemetry-collector) | [Collector](https://opentelemetry.io/docs/collector/) |
| DataWay (HTTP ingest endpoint of a workspace) | [Logs API intake](https://docs.datadoghq.com/api/latest/logs/) | [Loki push API](https://grafana.com/docs/loki/latest/reference/loki-http-api/); [Prometheus remote write](https://prometheus.io/docs/specs/prw/remote_write_spec/) | [Elasticsearch REST APIs (bulk)](https://www.elastic.co/docs/reference/elasticsearch/rest-apis) | [HTTP Event Collector](https://help.splunk.com/en/splunk-enterprise/get-started/get-data-in/10.6/get-data-with-http-event-collector/set-up-and-use-http-event-collector-in-splunk-web) | [OTLP/HTTP](https://opentelemetry.io/docs/specs/otlp/) |

Each name links to the vendor's own documentation page (checked 2026-12-01). The names are the nearest equivalent, not a feature-for-feature match. **—** means no equivalent page was found in that vendor's docs during that check; it is not a claim that none exists.
