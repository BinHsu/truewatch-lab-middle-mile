# Day 4: OpenTelemetry, and testing what you send

Chapter 4 (week 1). Commands, in order: the first-mile lab, [Chapter by chapter](https://github.com/BinHsu/truewatch-lab-first-mile/tree/v0.4.2#chapter-by-chapter-the-commands); goal and mapping: [the plan](../middle-mile-plan.md). Fill this page in at the end of the day.

## What I learned today

Each item is something you can now do; tick it only when that day's `PASS` output shows it.

1. Send OTLP metric + span to DataKit's OpenTelemetry input.
2. Run the payload-contract tests inside the emitter image and read the pass/skip counts honestly (a skip is not a pass).
3. Explain what changes between OTLP straight to a backend and OTLP through an agent.

My notes (what surprised me, what I would do differently):

-

## What competitors call it

| TrueWatch concept | Datadog | Grafana / Prometheus / Loki / Tempo | Elastic | Splunk | OpenTelemetry |
|---|---|---|---|---|---|
| OTLP input (DataKit `opentelemetry`) | [OpenTelemetry in Datadog](https://docs.datadoghq.com/opentelemetry/) | [otelcol.receiver.otlp](https://grafana.com/docs/alloy/latest/reference/components/otelcol/otelcol.receiver.otlp/) | [OpenTelemetry with Elastic APM](https://www.elastic.co/docs/solutions/observability/apm/opentelemetry) | [Splunk Distribution of the OpenTelemetry Collector](https://help.splunk.com/en/splunk-observability-cloud/manage-data/splunk-distribution-of-the-opentelemetry-collector/get-started-with-the-splunk-distribution-of-the-opentelemetry-collector) | [OTLP](https://opentelemetry.io/docs/specs/otlp/) |
| DataKit (agent on the host) | [Datadog Agent](https://docs.datadoghq.com/agent/) | [Grafana Alloy](https://grafana.com/docs/alloy/latest/) | [Elastic Agent](https://www.elastic.co/docs/reference/fleet) | [Universal Forwarder](https://help.splunk.com/en/splunk-cloud-platform/forward-and-process-data/universal-forwarder-manual/10.6/about-the-universal-forwarder/about-the-universal-forwarder); [Splunk Distribution of the OpenTelemetry Collector](https://help.splunk.com/en/splunk-observability-cloud/manage-data/splunk-distribution-of-the-opentelemetry-collector/get-started-with-the-splunk-distribution-of-the-opentelemetry-collector) | [Collector](https://opentelemetry.io/docs/collector/) |

Each name links to the vendor's own documentation page (checked 2026-12-01). The names are the nearest equivalent, not a feature-for-feature match. **—** means no equivalent page was found in that vendor's docs during that check; it is not a claim that none exists.
