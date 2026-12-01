# Day 6: Cluster, namespace, Kafka, and clean hands

Chapter 6 (week 2). Goal, steps and checks: [the plan](../middle-mile-plan.md); bring it up with `scripts/mm/chapter.sh 6` (manifests `k8s/chapters/ch06`). Fill this page in at the end of the day.

## What I learned today

Each item is something you can now do; tick it only when that day's `PASS` output shows it.

1. Start the `mm-local` cluster without touching any other colima profile.
2. Read a `check-clean` output line by line and say what each `PASS` proves (`RESULT PASS check-clean`).
3. Produce records into Kafka and reconcile `sent = kafka offset` per step.
4. Show the control case: a PVC left on purpose makes `verify-empty` print `FAIL PVCs left` and `RESULT FAIL`.
5. Tear down and get `RESULT PASS verify-empty`.

My notes (what surprised me, what I would do differently):

-

## What competitors call it

| TrueWatch concept | Datadog | Grafana / Prometheus / Loki / Tempo | Elastic | Splunk | OpenTelemetry |
|---|---|---|---|---|---|
| Tags on every resource (`Owner`, `Purpose`) | [Tagging](https://docs.datadoghq.com/getting_started/tagging/) | — | — | — | — |
| Kafka as a delivery destination | [Observability Pipelines Kafka destination](https://docs.datadoghq.com/observability_pipelines/destinations/kafka/) | [otelcol.exporter.kafka](https://grafana.com/docs/alloy/latest/reference/components/otelcol/otelcol.exporter.kafka/) | [Logstash Kafka output](https://www.elastic.co/docs/reference/logstash/plugins/plugins-outputs-kafka) | [Splunk Connect for Kafka (reads from Kafka into Splunk)](https://docs.splunk.com/Documentation/KafkaConnect/latest/User/About) | [Kafka exporter](https://github.com/open-telemetry/opentelemetry-collector-contrib/tree/main/exporter/kafkaexporter) |

Each name links to the vendor's own documentation page (checked 2026-12-01). The names are the nearest equivalent, not a feature-for-feature match. **—** means no equivalent page was found in that vendor's docs during that check; it is not a claim that none exists.
