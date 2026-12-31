# Day 12: The week-2 stack on EKS

Chapter 12 (week 3). Plan: [middle-mile-plan.md](../middle-mile-plan.md). Fill this page in at the end of the day.

## Goal, steps and checks

**Goal**: the whole week-2 stack (Kafka, FlowPorts, DataKit as a DaemonSet, the app with Beacon, NetFlowScout) on an
EKS cluster you build with the aws CLI, and the Day 9 three-way join repeated there.

**Steps** (every command with `TRAINEE=<you> AWS_PROFILE=<profile> AWS_REGION=<region>`):

1. `scripts/aws/check-credentials.sh`, then `scripts/aws/check-clean.sh` -> `RESULT PASS`.
2. `CHAPTER=12 scripts/aws/eks-updown.sh up`: the chapter-11 pieces named `tw-mile-<you>-c12*`, but 2 x t4g.medium
   nodes, plus an IAM role for the EBS CSI driver (EKS Pod Identity, no OIDC provider), the add-ons
   `eks-pod-identity-agent` and `aws-ebs-csi-driver`, and four ECR repositories `tw-mile-<you>-c12-<image>`.
   Keep this cluster until the end of Day 15 (about 4.4 USD per 24 hours; how to pay less is in the plan, week 3).
3. `scripts/mm/cluster-up.sh` (its docker builds the images), then `scripts/aws/eks-stack.sh images`: builds the four lab images for arm64 on your laptop and pushes them to your ECR.
   Nodes cannot pull images that exist only on a laptop.
4. `scripts/aws/eks-stack.sh up`: applies `k8s/overlays/eks` and configures FlowPorts (Kafka destination only).
5. `scripts/aws/eks-stack.sh probe c1`: the story probe and `join-kafka.py` on the Kafka copy.
6. `MM_TARGET=eks CHAPTER=7 scripts/mm/load-ramp.sh 10 100`.

What `k8s/overlays/eks` changes against `k8s/overlays/local`: Kafka's claim uses the StorageClass `mm-<you>-gp3`
(EBS CSI driver; every volume tagged `Owner`, `Purpose`, `tw-poc` and `Name=tw-mile-<you>-c12-kafka`); images come
from ECR with `imagePullPolicy: IfNotPresent`; every pod asks for an arm64 node and sets a memory request below its
limit; the topic `lab-events` uses `message.timestamp.type=LogAppendTime` (Day 15 needs it).

**Checks**:

- probe: `PASS join 3/3: trace_id = IP + port on the wire, span found, device line found, per request`.
- load-ramp: one `PASS step ...: <sent> = <FlowPorts sent> = <Kafka records>` line per rate, `RESULT PASS`.
- Teardown happens on Day 15. If you stop here instead: `CHAPTER=12 scripts/aws/eks-updown.sh down`, then
  `scripts/aws/verify-empty.sh` -> `RESULT PASS`. The usual leftover is the Kafka volume: `down` deletes the
  namespace first, so the CSI driver can still delete the volume, and afterwards deletes any volume still tagged
  with your name. verify-empty reports a missed one as `FAIL EBS volumes left: vol-...`.

**Not covered**: amd64 nodes (gap list row 6), private clusters, a load balancer in front of the app.

## Real run (2026-12-04, us-east-1)

What the reference run printed, so you can compare yours:

- `CHAPTER=12 eks-updown.sh up`: 734 s in all (cluster ACTIVE after 528 s, node group after 657 s, both add-ons
  ACTIVE after 729 s). The add-ons `eks-pod-identity-agent` and `aws-ebs-csi-driver` were offered for EKS 1.35.
  Two nodes `Ready`, `v1.35.9-eks-9adbfea`, `aarch64`.
- `eks-stack.sh images`: 82 s, `RESULT PASS images pushed to ECR tw-mile-<you>-c12-*`.
- `eks-stack.sh up`: `RESULT PASS up mm-<you> on eks tw-mile-<you>-c12`. The Kafka claim got a 2 GiB gp3 volume tagged
  `Name=tw-mile-<you>-c12-kafka`.
- `probe c1`: `PASS join 3/3`. Load ramp: `PASS step ...: 100 = 100 = 100` and `1000 = 1000 = 1000`.

What went wrong in that run, and the fix: the DataKit pod on the node that runs Kafka and FlowPorts stayed `Pending`
with `1 Insufficient memory`. Each component set only a memory limit, and Kubernetes then uses the limit as the
request, so every pod asked for 1 GiB on nodes that offer 3.2 GiB. The reference run was unblocked by hand with a 256Mi
request for DataKit. `k8s/overlays/eks` now sets a memory request for every container, small enough that all pods fit
even on one node; `python3 scripts/aws/test/stack_check.py` does the sum offline.

## Second run (2026-12-31), after the repairs

`up` 760 s; `images` about a minute with a warm docker cache; `eks-stack.sh up` about 2 minutes, DataKit ready on both nodes without help; `probe` `3/3`;
load ramp `100 = 100 = 100` and `1000 = 1000 = 1000`.

## What I learned today

Each item is something you can now do; tick it only when that day's `PASS` output shows it.

1. Apply the `eks` overlay and say what differs from `local` (storage class, node architecture).
2. Repeat the probe join on EKS (`3/3` by `trace_id` in Kafka).
3. Find and remove the usual leftover, the Kafka PVC's EBS volume, before `verify-empty`.

My notes (what surprised me, what I would do differently):

-

## What competitors call it

| TrueWatch concept | Datadog | Grafana / Prometheus / Loki / Tempo | Elastic | Splunk | OpenTelemetry |
|---|---|---|---|---|---|
| DataKit as a Kubernetes [DaemonSet](https://kubernetes.io/docs/concepts/workloads/controllers/daemonset/) | [Agent on Kubernetes](https://docs.datadoghq.com/containers/kubernetes/installation/) | [Alloy on Kubernetes](https://grafana.com/docs/alloy/latest/set-up/install/kubernetes/) | [Elastic Agent on Kubernetes](https://www.elastic.co/docs/reference/fleet/running-on-kubernetes-managed-by-fleet) | [Collector for Kubernetes (Helm)](https://help.splunk.com/en/splunk-observability-cloud/manage-data/splunk-distribution-of-the-opentelemetry-collector/get-started-with-the-splunk-distribution-of-the-opentelemetry-collector/collector-for-kubernetes/install-with-helm) | [Agent deployment pattern](https://opentelemetry.io/docs/collector/deploy/agent/); [Collector Helm chart](https://opentelemetry.io/docs/platforms/kubernetes/helm/collector/) |
| Kafka as a delivery destination | [Observability Pipelines Kafka destination](https://docs.datadoghq.com/observability_pipelines/destinations/kafka/) | [otelcol.exporter.kafka](https://grafana.com/docs/alloy/latest/reference/components/otelcol/otelcol.exporter.kafka/) | [Logstash Kafka output](https://www.elastic.co/docs/reference/logstash/plugins/plugins-outputs-kafka) | [Splunk Connect for Kafka (reads from Kafka into Splunk)](https://docs.splunk.com/Documentation/KafkaConnect/latest/User/About) | [Kafka exporter](https://github.com/open-telemetry/opentelemetry-collector-contrib/tree/main/exporter/kafkaexporter) |

Each name links to the vendor's own documentation page (checked 2026-12-01). The names are the nearest equivalent, not a feature-for-feature match. **—** means no equivalent page was found in that vendor's docs during that check; it is not a claim that none exists.
