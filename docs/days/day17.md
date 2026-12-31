# Day 17: The week-2 stack on a cluster made by Terraform

Chapter 17 (week 4). Plan: [middle-mile-plan.md](../middle-mile-plan.md). Fill this page in at the end of the day.

## Goal, steps and checks

**Goal**: the Day 12 cluster as code (`terraform/ch17`: 2 x t4g.medium, the EBS CSI driver through EKS Pod Identity,
four ECR repositories), then the same in-cluster stack as Day 12, unchanged, with `EKS_CH=17`.

Every command runs with `TRAINEE=<you> AWS_PROFILE=<profile>` (and `EXPECT_ACCOUNT=<your 12-digit account id>` if you want Terraform to refuse any other account). Region `us-east-1` unless your cohort is told otherwise (`AWS_REGION`).

**Steps**:

1. check-clean as on Day 16; `scripts/tf/tf.sh init 17`; `scripts/tf/tf.sh plan 17` (read it: 3 roles, the add-ons
   `eks-pod-identity-agent` and `aws-ebs-csi-driver` with its Pod Identity association, 4 ECR repositories).
2. `scripts/tf/tf.sh apply 17`. Keep this cluster until the end of Day 20 (about 4.4 USD per 24 hours).
3. `scripts/mm/cluster-up.sh` (its docker builds the images), then `EKS_CH=17 scripts/aws/eks-stack.sh images`, `EKS_CH=17 scripts/aws/eks-stack.sh up`,
   `EKS_CH=17 scripts/aws/eks-stack.sh probe c1`.
4. `MM_TARGET=eks EKS_CH=17 CHAPTER=7 scripts/mm/load-ramp.sh 10 100`.

Why the inside of the cluster stays kubectl and kustomize: Terraform builds the AWS layer; the lab objects are the
week-2 components, and the course keeps one way to apply them. `EKS_CH=17` only changes the cluster name, the ECR
repository names (`tw-mile-<you>-c17-*`) and the volume tag `tw-poc=mile-week4`.

**Checks**:

- probe: `PASS join 3/3 ...`; load-ramp one `PASS step ...` per rate, `RESULT PASS`.
- If you stop here: `scripts/tf/tf.sh destroy 17` (it runs the in-cluster teardown first, so the CSI driver deletes
  the Kafka volume, then `terraform destroy`, then deletes any volume still tagged with your name and
  `tw-poc=mile-week4`), then `TW_POC=mile-week4 scripts/aws/verify-empty.sh` -> `RESULT PASS`.

**Not covered**: the Kubernetes or Helm Terraform providers (not used: one tool per layer); amd64 nodes (gap list
row 6).

## Real run (2026-12-31, us-east-1)

`apply 17` 678 s, two nodes `Ready`. `eks-stack.sh up` about 2 minutes, DataKit ready on both nodes. `probe` `3/3`; load
ramp `100 = 100 = 100` and `1000 = 1000 = 1000`.

## What I learned today

Each item is something you can now do; tick it only when that day's `PASS` output shows it.

1. Read in the plan how the EBS CSI driver gets its AWS permissions (Pod Identity association, no OIDC provider).
2. Explain why the Kafka volume is not in the Terraform state, and how it is still cleaned up.
3. Repeat the probe join on a Terraform-built cluster (`3/3`).

My notes (what surprised me, what I would do differently):

-

## What competitors call it

| TrueWatch concept | Datadog | Grafana / Prometheus / Loki / Tempo | Elastic | Splunk | OpenTelemetry |
|---|---|---|---|---|---|
| Terraform provider | [datadog provider](https://registry.terraform.io/providers/DataDog/datadog/latest/docs) | [grafana provider](https://registry.terraform.io/providers/grafana/grafana/latest/docs) | [elasticstack provider](https://registry.terraform.io/providers/elastic/elasticstack/latest/docs) | [signalfx provider (Observability Cloud)](https://registry.terraform.io/providers/splunk-terraform/signalfx/latest/docs) | — |
| DataKit as a Kubernetes [DaemonSet](https://kubernetes.io/docs/concepts/workloads/controllers/daemonset/) | [Agent on Kubernetes](https://docs.datadoghq.com/containers/kubernetes/installation/) | [Alloy on Kubernetes](https://grafana.com/docs/alloy/latest/set-up/install/kubernetes/) | [Elastic Agent on Kubernetes](https://www.elastic.co/docs/reference/fleet/running-on-kubernetes-managed-by-fleet) | [Collector for Kubernetes (Helm)](https://help.splunk.com/en/splunk-observability-cloud/manage-data/splunk-distribution-of-the-opentelemetry-collector/get-started-with-the-splunk-distribution-of-the-opentelemetry-collector/collector-for-kubernetes/install-with-helm) | [Agent deployment pattern](https://opentelemetry.io/docs/collector/deploy/agent/); [Collector Helm chart](https://opentelemetry.io/docs/platforms/kubernetes/helm/collector/) |
| Kafka as a delivery destination | [Observability Pipelines Kafka destination](https://docs.datadoghq.com/observability_pipelines/destinations/kafka/) | [otelcol.exporter.kafka](https://grafana.com/docs/alloy/latest/reference/components/otelcol/otelcol.exporter.kafka/) | [Logstash Kafka output](https://www.elastic.co/docs/reference/logstash/plugins/plugins-outputs-kafka) | [Splunk Connect for Kafka (reads from Kafka into Splunk)](https://docs.splunk.com/Documentation/KafkaConnect/latest/User/About) | [Kafka exporter](https://github.com/open-telemetry/opentelemetry-collector-contrib/tree/main/exporter/kafkaexporter) |

Each name links to the vendor's own documentation page (checked 2026-12-01; the same links as the earlier day pages, not re-checked for week 4). The names are the nearest equivalent, not a feature-for-feature match. **—** means no equivalent page was found in that vendor's docs during that check; it is not a claim that none exists.
