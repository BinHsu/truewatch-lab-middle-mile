# Day 11: An empty EKS cluster, up and down

Chapter 11 (week 3). Goal, steps and checks: [the plan](../middle-mile-plan.md). Fill this page in at the end of the day.

## What I learned today

Each item is something you can now do; tick it only when that day's `PASS` output shows it.

1. Create an EKS cluster and node group with `Owner` and `Purpose` tags on every resource.
2. Run the AWS `check-clean` and read one `PASS` line per resource type.
3. Delete the cluster and get `RESULT PASS verify-empty` the same day.
4. Explain why cost per trainee needs a cost-allocation tag and who decides that.

My notes (what surprised me, what I would do differently):

-

## What competitors call it

| TrueWatch concept | Datadog | Grafana / Prometheus / Loki / Tempo | Elastic | Splunk | OpenTelemetry |
|---|---|---|---|---|---|
| Tags on every resource (`Owner`, `Purpose`) | [Tagging](https://docs.datadoghq.com/getting_started/tagging/) | — | — | — | — |
| Cost per tag | [Cloud Cost Management](https://docs.datadoghq.com/cloud_cost_management/) | — | — | — | — |

Each name links to the vendor's own documentation page (checked 2026-12-01). The names are the nearest equivalent, not a feature-for-feature match. **—** means no equivalent page was found in that vendor's docs during that check; it is not a claim that none exists.
