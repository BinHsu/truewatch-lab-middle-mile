# Day 14: AWS-native perimeter sources (optional)

Chapter 14 (week 3). Goal, steps and checks: [the plan](../middle-mile-plan.md). Fill this page in at the end of the day.

## What I learned today

Each item is something you can now do; tick it only when that day's `PASS` output shows it.

1. Enable one AWS perimeter log on your own resources only.
2. Join a probe request to its ALB / VPC / WAF record by IP + time, allowing the documented delivery delay.
3. Include the log bucket and log groups in `verify-empty`.

My notes (what surprised me, what I would do differently):

-

## What competitors call it

| TrueWatch concept | Datadog | Grafana / Prometheus / Loki / Tempo | Elastic | Splunk | OpenTelemetry |
|---|---|---|---|---|---|
| AWS perimeter logs (ALB, VPC flow, WAF) | [ELB](https://docs.datadoghq.com/integrations/amazon-elb/); [VPC](https://docs.datadoghq.com/integrations/vpc/); [WAF](https://docs.datadoghq.com/integrations/amazon-waf/) | — | [AWS integration](https://www.elastic.co/docs/reference/integrations/aws) | — | — |
| Pipeline (parse a format once) | [Log pipelines](https://docs.datadoghq.com/logs/log_configuration/pipelines/) | [loki.process](https://grafana.com/docs/alloy/latest/reference/components/loki/loki.process/) | [Ingest pipelines](https://www.elastic.co/docs/manage-data/ingest/transform-enrich/ingest-pipelines) | [Edge Processor pipelines](https://help.splunk.com/en/splunk-cloud-platform/process-data-at-the-edge/use-edge-processors-for-splunk-cloud-platform/introduction/about-the-edge-processor-solution) | [transform processor](https://github.com/open-telemetry/opentelemetry-collector-contrib/tree/main/processor/transformprocessor) |

Each name links to the vendor's own documentation page (checked 2026-12-01). The names are the nearest equivalent, not a feature-for-feature match. **—** means no equivalent page was found in that vendor's docs during that check; it is not a claim that none exists.
