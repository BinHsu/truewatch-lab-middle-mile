# Day 16: An empty EKS cluster as code, up and down

Chapter 16 (week 4). Plan: [middle-mile-plan.md](../middle-mile-plan.md). Fill this page in at the end of the day.

## Goal, steps and checks

**Goal**: build the Day 11 cluster again, this time from Terraform code (`terraform/ch16`), read the plan before it
changes anything, then `terraform destroy` and prove with the same week-3 script that nothing is left.

Every command runs with `TRAINEE=<you> AWS_PROFILE=<profile>` (and `EXPECT_ACCOUNT=<your 12-digit account id>` if you want Terraform to refuse any other account). Region `us-east-1` unless your cohort is told otherwise (`AWS_REGION`).

**Steps**:

1. `scripts/aws/check-credentials.sh`, then `TW_POC=mile-week4 scripts/aws/check-clean.sh` -> `RESULT PASS`.
2. `scripts/tf/tf.sh init 16`: downloads the pinned AWS provider (version and hashes fixed by
   `terraform/ch16/.terraform.lock.hcl`, which init only reads) and puts the state at
   `.tools/run/tf-<you>/c16.tfstate` (local, git-ignored).
3. `scripts/tf/tf.sh plan 16`: read the plan. Count what it will create: 2 IAM roles, 4 policy attachments, 1 launch
   template, the cluster, 1 node group. Compare with what `scripts/aws/eks-updown.sh up` did by hand on Day 11.
4. `scripts/tf/tf.sh apply 16` (answer `yes`): Terraform creates them in dependency order and waits; then the script
   writes the kubeconfig and runs `kubectl get nodes`. Note the time it took.
5. `scripts/tf/tf.sh destroy 16` (answer `yes`), then `TW_POC=mile-week4 scripts/aws/verify-empty.sh`.

What the code fixes that the script had to check by hand: names (`tw-mile-<you>-c16*` from one `local`), tags
(`default_tags` on the provider plus explicit tags on what the launch template starts), the account
(`allowed_account_ids`), and order (Terraform's dependency graph replaces the script's waits).

**Checks**:

- check-clean `RESULT PASS`; `terraform plan` lists exactly the 9 resources above.
- load-ramp: not applicable (record apply and destroy time, as on Day 11).
- `scripts/tf/tf.sh destroy 16` ends with `state c16 is empty`, and verify-empty `RESULT PASS`: EKS still made
  things Terraform never knew about (the cluster security group, its ENIs, the Auto Scaling group, the instance
  profile), so an empty state is not proof on its own.

**Not covered**: remote state and state locking (one person, one laptop); Terraform modules from the public registry
(the course module `terraform/modules/eks-lab` is written here and small enough to read).

## Real run (2026-12-31, us-east-1)

`plan 16`: 9 to add, 0 to change, 0 to destroy. After `apply` one node `Ready`; `destroy` about 10 minutes; `state c16 is
empty`; `verify-empty` `RESULT PASS`.

## What I learned today

Each item is something you can now do; tick it only when that day's `PASS` output shows it.

1. Read a `terraform plan` and match each resource to a Day 11 aws CLI call.
2. Say where the state lives, why it is not in git, and what happens if you lose it.
3. Destroy with Terraform and still prove it with `verify-empty`, and name one thing EKS created outside the state.

My notes (what surprised me, what I would do differently):

-

## What competitors call it

| TrueWatch concept | Datadog | Grafana / Prometheus / Loki / Tempo | Elastic | Splunk | OpenTelemetry |
|---|---|---|---|---|---|
| Terraform provider | [datadog provider](https://registry.terraform.io/providers/DataDog/datadog/latest/docs) | [grafana provider](https://registry.terraform.io/providers/grafana/grafana/latest/docs) | [elasticstack provider](https://registry.terraform.io/providers/elastic/elasticstack/latest/docs) | [signalfx provider (Observability Cloud)](https://registry.terraform.io/providers/splunk-terraform/signalfx/latest/docs) | — |
| Tags on every resource (`Owner`, `Purpose`) | [Tagging](https://docs.datadoghq.com/getting_started/tagging/) | — | — | — | — |

Each name links to the vendor's own documentation page (checked 2026-12-01; the same links as the earlier day pages, not re-checked for week 4). The names are the nearest equivalent, not a feature-for-feature match. **—** means no equivalent page was found in that vendor's docs during that check; it is not a claim that none exists.
