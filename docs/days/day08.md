# Day 8: The app, Beacon, and DataKit as a DaemonSet

Chapter 8 (week 2). Goal, steps and checks: [the plan](../middle-mile-plan.md); bring it up with `scripts/mm/chapter.sh 8` (manifests `k8s/chapters/ch08`). Fill this page in at the end of the day.

## What I learned today

Each item is something you can now do; tick it only when that day's `PASS` output shows it.

1. Run DataKit as a DaemonSet and point the app's OTLP at the DataKit on its own node.
2. Join each Beacon finding to its request span by `trace_id` (`3/3`).
3. Explain the wait before counting (DataKit batches) and show requests = server spans per step after it (`CHAPTER=8 load-ramp.sh`).
4. Tell a route-A finding (security event) from a route-B finding (log).

My notes (what surprised me, what I would do differently):

-

## What competitors call it

| TrueWatch concept | Datadog | Grafana / Prometheus / Loki / Tempo | Elastic | Splunk | OpenTelemetry |
|---|---|---|---|---|---|
| DataKit as a Kubernetes [DaemonSet](https://kubernetes.io/docs/concepts/workloads/controllers/daemonset/) | [Agent on Kubernetes](https://docs.datadoghq.com/containers/kubernetes/installation/) | [Alloy on Kubernetes](https://grafana.com/docs/alloy/latest/set-up/install/kubernetes/) | [Elastic Agent on Kubernetes](https://www.elastic.co/docs/reference/fleet/running-on-kubernetes-managed-by-fleet) | [Collector for Kubernetes (Helm)](https://help.splunk.com/en/splunk-observability-cloud/manage-data/splunk-distribution-of-the-opentelemetry-collector/get-started-with-the-splunk-distribution-of-the-opentelemetry-collector/collector-for-kubernetes/install-with-helm) | [Agent deployment pattern](https://opentelemetry.io/docs/collector/deploy/agent/); [Collector Helm chart](https://opentelemetry.io/docs/platforms/kubernetes/helm/collector/) |
| OTLP input (DataKit `opentelemetry`) | [OpenTelemetry in Datadog](https://docs.datadoghq.com/opentelemetry/) | [otelcol.receiver.otlp](https://grafana.com/docs/alloy/latest/reference/components/otelcol/otelcol.receiver.otlp/) | [OpenTelemetry with Elastic APM](https://www.elastic.co/docs/solutions/observability/apm/opentelemetry) | [Splunk Distribution of the OpenTelemetry Collector](https://help.splunk.com/en/splunk-observability-cloud/manage-data/splunk-distribution-of-the-opentelemetry-collector/get-started-with-the-splunk-distribution-of-the-opentelemetry-collector) | [OTLP](https://opentelemetry.io/docs/specs/otlp/) |
| APM trace / span | [APM](https://docs.datadoghq.com/tracing/) | [Tempo](https://grafana.com/docs/tempo/latest/) | [Elastic APM](https://www.elastic.co/docs/solutions/observability/apm) | [Splunk APM](https://help.splunk.com/en/splunk-observability-cloud/monitor-application-performance/introduction-to-splunk-apm) | [Traces](https://opentelemetry.io/docs/concepts/signals/traces/) |
| Security events from an in-app agent (Beacon findings, `E::`) | [App and API Protection](https://docs.datadoghq.com/security/application_security/) | — | [Elastic Security (SIEM side, not in-app)](https://www.elastic.co/docs/solutions/security) | [Enterprise Security (SIEM side, not in-app)](https://help.splunk.com/en/splunk-enterprise-security-8) | — |

Each name links to the vendor's own documentation page (checked 2026-12-01). The names are the nearest equivalent, not a feature-for-feature match. **—** means no equivalent page was found in that vendor's docs during that check; it is not a claim that none exists.
