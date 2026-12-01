# Day 7: FlowPorts as the pipe, CEF at the perimeter

Chapter 7 (week 2). Goal, steps and checks: [the plan](../middle-mile-plan.md); bring it up with `scripts/mm/chapter.sh 7` (manifests `k8s/chapters/ch07`). Fill this page in at the end of the day.

## What I learned today

Each item is something you can now do; tick it only when that day's `PASS` output shows it.

1. Configure a FlowPorts socket flow with the CEF pipeline and publish it.
2. Reconcile three counts for the CEF flow: sent = FlowPorts received = Kafka offset.
3. Show the device row time equals the CEF `rt` and say which pipeline line makes it so.
4. Explain why FlowPorts' drop counters are not enough and the sender's own count is needed (appendix A1).

My notes (what surprised me, what I would do differently):

-

## What competitors call it

| TrueWatch concept | Datadog | Grafana / Prometheus / Loki / Tempo | Elastic | Splunk | OpenTelemetry |
|---|---|---|---|---|---|
| FlowPorts: one pipe, several destinations | [Observability Pipelines](https://docs.datadoghq.com/observability_pipelines/) | [Grafana Alloy](https://grafana.com/docs/alloy/latest/) | [Logstash](https://www.elastic.co/docs/reference/logstash) | [Edge Processor](https://help.splunk.com/en/splunk-cloud-platform/process-data-at-the-edge/use-edge-processors-for-splunk-cloud-platform/introduction/about-the-edge-processor-solution) | [Collector pipelines](https://opentelemetry.io/docs/collector/configuration/) |
| Pipeline (parse a format once) | [Log pipelines](https://docs.datadoghq.com/logs/log_configuration/pipelines/) | [loki.process](https://grafana.com/docs/alloy/latest/reference/components/loki/loki.process/) | [Ingest pipelines](https://www.elastic.co/docs/manage-data/ingest/transform-enrich/ingest-pipelines) | [Edge Processor pipelines](https://help.splunk.com/en/splunk-cloud-platform/process-data-at-the-edge/use-edge-processors-for-splunk-cloud-platform/introduction/about-the-edge-processor-solution) | [transform processor](https://github.com/open-telemetry/opentelemetry-collector-contrib/tree/main/processor/transformprocessor) |
| Socket input for syslog / CEF lines | [Agent log collection (TCP/UDP)](https://docs.datadoghq.com/agent/logs/) | [loki.source.syslog](https://grafana.com/docs/alloy/latest/reference/components/loki/loki.source.syslog/) | [CEF integration](https://www.elastic.co/docs/reference/integrations/cef) | [Splunk Connect for Syslog](https://splunk.github.io/splunk-connect-for-syslog/main/) | [syslog receiver](https://github.com/open-telemetry/opentelemetry-collector-contrib/tree/main/receiver/syslogreceiver) |
| Kafka as a delivery destination | [Observability Pipelines Kafka destination](https://docs.datadoghq.com/observability_pipelines/destinations/kafka/) | [otelcol.exporter.kafka](https://grafana.com/docs/alloy/latest/reference/components/otelcol/otelcol.exporter.kafka/) | [Logstash Kafka output](https://www.elastic.co/docs/reference/logstash/plugins/plugins-outputs-kafka) | [Splunk Connect for Kafka (reads from Kafka into Splunk)](https://docs.splunk.com/Documentation/KafkaConnect/latest/User/About) | [Kafka exporter](https://github.com/open-telemetry/opentelemetry-collector-contrib/tree/main/exporter/kafkaexporter) |

Each name links to the vendor's own documentation page (checked 2026-12-01). The names are the nearest equivalent, not a feature-for-feature match. **—** means no equivalent page was found in that vendor's docs during that check; it is not a claim that none exists.
