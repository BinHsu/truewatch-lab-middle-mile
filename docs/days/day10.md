# Day 10: Load ramp and a broken broker

Chapter 10 (week 2). Goal, steps and checks: [the plan](../middle-mile-plan.md); bring it up with `scripts/mm/chapter.sh 10`, then `CHAPTER=10 scripts/mm/load-ramp.sh` and `scripts/mm/broker-drill.sh`. Fill this page in at the end of the day.

## What I learned today

Each item is something you can now do; tick it only when that day's `PASS` output shows it.

1. Run `CHAPTER=10 load-ramp.sh` and read sent = FlowPorts sent = Kafka records at 10, 100 and 1000 lines/s.
2. Run `broker-drill.sh`: the Kafka pod is deleted mid-run; show no loss, `0 duplicates` and contiguous offsets.
3. Use FlowPorts delivery state, not Kafka timestamps, to see an outage.
4. Tear down and get `RESULT PASS verify-empty`.

My notes (what surprised me, what I would do differently):

-

## What competitors call it

| TrueWatch concept | Datadog | Grafana / Prometheus / Loki / Tempo | Elastic | Splunk | OpenTelemetry |
|---|---|---|---|---|---|
| Delivery state, retry and buffering toward a destination | — | — | [Logstash persistent queues](https://www.elastic.co/docs/reference/logstash/persistent-queues) | — | [Collector resiliency](https://opentelemetry.io/docs/collector/resiliency/) |
| Kafka as a delivery destination | [Observability Pipelines Kafka destination](https://docs.datadoghq.com/observability_pipelines/destinations/kafka/) | [otelcol.exporter.kafka](https://grafana.com/docs/alloy/latest/reference/components/otelcol/otelcol.exporter.kafka/) | [Logstash Kafka output](https://www.elastic.co/docs/reference/logstash/plugins/plugins-outputs-kafka) | [Splunk Connect for Kafka (reads from Kafka into Splunk)](https://docs.splunk.com/Documentation/KafkaConnect/latest/User/About) | [Kafka exporter](https://github.com/open-telemetry/opentelemetry-collector-contrib/tree/main/exporter/kafkaexporter) |

Each name links to the vendor's own documentation page (checked 2026-12-01). The names are the nearest equivalent, not a feature-for-feature match. **—** means no equivalent page was found in that vendor's docs during that check; it is not a claim that none exists.
