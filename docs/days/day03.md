# Day 3: DDTrace and StatsD

Chapter 3 (week 1). Commands, in order: the first-mile lab, [Chapter by chapter](https://github.com/BinHsu/truewatch-lab-first-mile/tree/v0.4.1#chapter-by-chapter-the-commands); goal and mapping: [the plan](../middle-mile-plan.md). Fill this page in at the end of the day.

## What I learned today

Each item is something you can now do; tick it only when that day's `PASS` output shows it.

1. Send a span and a StatsD metric through DataKit and find both (find the span in APM by hand).
2. Tell a trace id from a span id in a stored span.
3. Say which DataKit inputs had to be enabled for this and where that is set.

My notes (what surprised me, what I would do differently):

-

## What competitors call it

| TrueWatch concept | Datadog | Grafana / Prometheus / Loki / Tempo | Elastic | Splunk | OpenTelemetry |
|---|---|---|---|---|---|
| APM trace / span | [APM](https://docs.datadoghq.com/tracing/) | [Tempo](https://grafana.com/docs/tempo/latest/) | [Elastic APM](https://www.elastic.co/docs/solutions/observability/apm) | [Splunk APM](https://help.splunk.com/en/splunk-observability-cloud/monitor-application-performance/introduction-to-splunk-apm) | [Traces](https://opentelemetry.io/docs/concepts/signals/traces/) |
| StatsD input of DataKit | [DogStatsD](https://docs.datadoghq.com/extend/dogstatsd/) | [statsd_exporter (Prometheus)](https://github.com/prometheus/statsd_exporter) | — | — | [statsd receiver](https://github.com/open-telemetry/opentelemetry-collector-contrib/tree/main/receiver/statsdreceiver) |

Each name links to the vendor's own documentation page (checked 2026-12-01). The names are the nearest equivalent, not a feature-for-feature match. **—** means no equivalent page was found in that vendor's docs during that check; it is not a claim that none exists.
