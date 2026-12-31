# Day 14: AWS-native perimeter sources (optional)

Chapter 14 (week 3). Plan: [middle-mile-plan.md](../middle-mile-plan.md). Fill this page in at the end of the day.

## Goal, steps and checks

**Goal**: put an AWS-native record of the perimeter next to the fictional CEF device: VPC flow logs on your own
nodes' network interfaces. Then find one probe request in them by client IP + port.

**Steps** (on the Day 12 cluster; optional):

1. `scripts/aws/c14-flowlogs.sh up`. This creates the log group `tw-mile-<you>-c14-flowlogs` (kept 1 day), the IAM
   role `tw-mile-<you>-c14-flowlogs-role` (it may write only to that log group), and one flow log per network
   interface of your nodes. Run it again if pods were added since: the VPC CNI attaches more interfaces as they are
   needed.
2. `scripts/aws/c14-flowlogs.sh join c3`. It runs the probe, then reads the flow logs for up to 12 minutes, because
   AWS delivers flow logs on a best-effort basis, usually within minutes.

Why the request appears at all: the probe Job runs on the node that does not run the app, so each request leaves one
node's interface and enters the other's. Nothing is opened to the internet. Flow logs are set on interfaces, never
on a subnet or the VPC, because the default VPC is shared with other people's resources.

**Checks**:

- `3/3 probe requests found in the VPC flow logs` (flow record `srcaddr` + `srcport` = the client IP + port that
  NetFlowScout saw), then `RESULT PASS flowlog join c3`.
- verify-empty also covers flow logs (by tag, by our log group, by our role), the log group and the role.

**Not covered**: ALB access logs and WAF logs (both need a load balancer in front of a deliberately vulnerable
app); routing the flow records into FlowPorts (the join runs on the laptop); account-wide collection.

## Real run (2026-12-04, us-east-1)

- `c14-flowlogs.sh up`: 19 s. Log group (1 day), role, and flow logs on 5 node interfaces (traffic ALL, 60 s), all
  `ACTIVE` and tagged.
- `c14-flowlogs.sh join c3`: 111 s including delivery. `3/3 probe requests found in the VPC flow logs`, each matched
  by client IP + port to one `ACCEPT` record toward the app on port 8080, then `RESULT PASS flowlog join c3`.

## Second run (2026-12-31)

`up` 26 s, flow logs on 5 node interfaces. `join b3` waited about a minute for the first record, then probed: `3/3 probe
requests found in the VPC flow logs` at the first look, `RESULT PASS flowlog join b3`.

## If the join finds nothing

AWS begins to record about a minute after a flow log is made, and a request before that is never found (seen on
2026-12-31 in chapter 19: the probe was 55 s too early). `join`
therefore waits for the first record before it probes. Still nothing after its 12 minutes? Run `join` again with a new marker.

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
