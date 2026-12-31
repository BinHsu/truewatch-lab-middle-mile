# Day 19: Flow logs as code (optional)

Chapter 19 (week 4). Plan: [middle-mile-plan.md](../middle-mile-plan.md). Fill this page in at the end of the day.

## Goal, steps and checks

**Goal**: the Day 14 VPC flow logs as code (`terraform/ch19`): a log group `tw-mile-<you>-c19-flowlogs` (1 day), a
role only VPC Flow Logs in your own account can use, a policy that writes only to that log group, and one flow log
per network interface of your chapter-17 nodes; then the same join by client IP + port.

Every command runs with `TRAINEE=<you> AWS_PROFILE=<profile>` (and `EXPECT_ACCOUNT=<your 12-digit account id>` if you want Terraform to refuse any other account). Region `us-east-1` unless your cohort is told otherwise (`AWS_REGION`).

**Steps**:

1. `scripts/tf/tf.sh init 19`, `plan 19` (read it: which interfaces did the data sources find?), `apply 19`.
2. `scripts/tf/tf.sh join c4`: the probe on the other node, then the flow records joined to what NetFlowScout saw
   (up to 12 minutes: AWS delivers flow logs on a best-effort basis).
3. `scripts/tf/tf.sh plan 19` again after the pods have started: the VPC CNI attaches more interfaces as pods start,
   so the plan may want to add flow logs. Apply it, or explain why you did not.

**Checks**:

- `RESULT PASS flowlog join c4`.
- The second plan: either `RESULT PASS plan c19: no changes` or `RESULT CHANGES` with only `aws_flow_log` additions.
- `scripts/tf/tf.sh destroy 19` (before Day 20's `destroy 17`, which refuses otherwise).

**Not covered**: subnet- or VPC-wide flow logs (the default VPC is shared with other people's resources); ALB and WAF
logs (they need a load balancer in front of the deliberately vulnerable app).

## Real run (2026-12-31, us-east-1)

`plan 19`: 8 to add (log group, role, inline policy, 5 flow logs). `apply` 9 s. The first `join` found nothing: the probe ran
14 s after the flow logs were made, and AWS began to record 69 s after they were made. `join` waits for the first record
now. The next one: `3/3`, `RESULT PASS flowlog join`, after about 2 minutes.

## What I learned today

Each item is something you can now do; tick it only when that day's `PASS` output shows it.

1. Use data sources to point Terraform at things it did not create (the node interfaces).
2. Read a plan that changed because the world changed, not the code.
3. Join one probe request to its flow record by client IP + port.

My notes (what surprised me, what I would do differently):

-

## What competitors call it

| TrueWatch concept | Datadog | Grafana / Prometheus / Loki / Tempo | Elastic | Splunk | OpenTelemetry |
|---|---|---|---|---|---|
| AWS perimeter logs (ALB, VPC flow, WAF) | [ELB](https://docs.datadoghq.com/integrations/amazon-elb/); [VPC](https://docs.datadoghq.com/integrations/vpc/); [WAF](https://docs.datadoghq.com/integrations/amazon-waf/) | — | [AWS integration](https://www.elastic.co/docs/reference/integrations/aws) | — | — |
| Terraform provider | [datadog provider](https://registry.terraform.io/providers/DataDog/datadog/latest/docs) | [grafana provider](https://registry.terraform.io/providers/grafana/grafana/latest/docs) | [elasticstack provider](https://registry.terraform.io/providers/elastic/elasticstack/latest/docs) | [signalfx provider (Observability Cloud)](https://registry.terraform.io/providers/splunk-terraform/signalfx/latest/docs) | — |

Each name links to the vendor's own documentation page (checked 2026-12-01; the same links as the earlier day pages, not re-checked for week 4). The names are the nearest equivalent, not a feature-for-feature match. **—** means no equivalent page was found in that vendor's docs during that check; it is not a claim that none exists.
