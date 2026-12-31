# Day 11: An empty EKS cluster, up and down

Chapter 11 (week 3). Goal, steps and checks: [the plan](../middle-mile-plan.md). Fill this page in at the end of the day.

## Commands

Prerequisites and exports: [README, chapters 11-20](../../README.md#course-chapters-1-20). Then:

```bash
scripts/aws/check-credentials.sh        # RESULT PASS; read the account and the role it prints
scripts/aws/check-clean.sh              # RESULT PASS
scripts/aws/eks-updown.sh up            # ends with one node Ready
scripts/aws/eks-updown.sh down
scripts/aws/verify-empty.sh             # RESULT PASS
```

Real run (2026-12-04, us-east-1): `up` 584 s (cluster ACTIVE after 452 s, node group after 579 s), one node `Ready`,
`v1.35.9`, `aarch64`; `verify-empty` `RESULT PASS`; about 0.04 USD at list prices.

Real run (2026-12-31, us-east-1): `up` 521 s (cluster ACTIVE after 421 s), one node `Ready`, `v1.35.12`; `down` 590 s
(node group deleted after 499 s, cluster after 565 s); `verify-empty` afterwards `RESULT PASS`.

## What I learned today

Each item is something you can now do; tick it only when that day's `PASS` output shows it.

1. Create an EKS cluster and node group with the aws CLI, with `Owner`, `Purpose` and `tw-poc` tags on every resource.
2. Run the AWS `check-clean` and read one `PASS` line per resource type.
3. Delete the cluster and get `RESULT PASS verify-empty` the same day.
4. Explain why cost per trainee needs a cost-allocation tag and who decides that.

How you get into the cluster: `eks-updown.sh up` creates it with authentication mode `API` and
`bootstrapClusterCreatorAdminPermissions=true`, so EKS gives the identity that created it an access entry with
cluster-admin. `aws eks update-kubeconfig` then writes a kubeconfig that asks `aws eks get-token` for a token as that
same identity. Nobody edits the `aws-auth` ConfigMap; to let a second person in you would add an access entry
(`aws eks create-access-entry`), not a ConfigMap line. If you rerun with a different AWS profile than the one that
created the cluster, `kubectl` answers `Unauthorized`.

My notes (what surprised me, what I would do differently):

-

## What competitors call it

| TrueWatch concept | Datadog | Grafana / Prometheus / Loki / Tempo | Elastic | Splunk | OpenTelemetry |
|---|---|---|---|---|---|
| Tags on every resource (`Owner`, `Purpose`) | [Tagging](https://docs.datadoghq.com/getting_started/tagging/) | — | — | — | — |
| Cost per tag | [Cloud Cost Management](https://docs.datadoghq.com/cloud_cost_management/) | — | — | — | — |

Each name links to the vendor's own documentation page (checked 2026-12-01). The names are the nearest equivalent, not a feature-for-feature match. **—** means no equivalent page was found in that vendor's docs during that check; it is not a claim that none exists.
