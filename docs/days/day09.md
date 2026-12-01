# Day 9: NetFlowScout on the wire, three views joined

Chapter 9 (week 2). Goal, steps and checks: [the plan](../middle-mile-plan.md); bring it up with `scripts/mm/chapter.sh 9` (manifests `k8s/chapters/ch09`). Fill this page in at the end of the day.

## What I learned today

Each item is something you can now do; tick it only when that day's `PASS` output shows it.

1. Run NetFlowScout in the app pod's network namespace with only `NET_RAW` and `NET_ADMIN`.
2. Join the three views for the probe: `trace_id` 3/3, IP + source port to the same wire row, device line by IP + path + time.
3. Say why the IP + port join holds here and where it would break (keep-alive, NAT, proxies).
4. Read `traceparent` in a captured request and match it to the span.

My notes (what surprised me, what I would do differently):

-

## What competitors call it

| TrueWatch concept | Datadog | Grafana / Prometheus / Loki / Tempo | Elastic | Splunk | OpenTelemetry |
|---|---|---|---|---|---|
| Network capture on the wire (NetFlowScout) | [Cloud Network Monitoring](https://docs.datadoghq.com/network_monitoring/cloud_network_monitoring/) | [Beyla network metrics](https://grafana.com/docs/beyla/latest/network/) | [Packetbeat](https://www.elastic.co/docs/reference/beats/packetbeat) | [Splunk Stream](https://docs.splunk.com/Documentation/StreamApp/latest/DeployStreamApp/AboutSplunkStream) | — |
| Trace context in the request (`traceparent`) | [Trace context propagation](https://docs.datadoghq.com/tracing/trace_collection/trace_context_propagation/) | — | — | — | [Context propagation](https://opentelemetry.io/docs/concepts/context-propagation/); [W3C Trace Context](https://www.w3.org/TR/trace-context/) |

Each name links to the vendor's own documentation page (checked 2026-12-01). The names are the nearest equivalent, not a feature-for-feature match. **—** means no equivalent page was found in that vendor's docs during that check; it is not a claim that none exists.
