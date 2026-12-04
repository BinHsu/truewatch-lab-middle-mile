#!/usr/bin/env python3
"""Everything of one trainee that must not exist in an empty AWS account region. Read-only.

Prints one PASS or FAIL line per resource type (and INFO lines), for scripts/aws/check-clean.sh and verify-empty.sh.
Settings come from the environment that scripts/aws/lib.sh exports: TRAINEE, AWS_PREFIX, PURPOSE, TW_POC, AWS_REGION
(and AWS_PROFILE, read by the aws CLI itself).

Only describe/list/get/head calls. Every item a server-side filter returns is checked again here against the same
rule, so other people's resources are never printed, even when a filter is wider than intended. A call that fails is
a FAIL for its type: an unreadable type is not an empty one.
"""
import json
import os
import subprocess
from concurrent.futures import ThreadPoolExecutor

T = os.environ["TRAINEE"]
P = os.environ["AWS_PREFIX"]
PURPOSE = os.environ["PURPOSE"]
TW_POC = os.environ["TW_POC"]
REGION = os.environ["AWS_REGION"]
WHO = f"{T} (name {P}*, tags Owner={T} + Purpose/tw-poc)"

# Tags whose VALUE is a cluster or stack name: set by EKS, eksctl, the VPC CNI, the EBS CSI driver and the
# load balancer controller on resources they create without our own tags.
CLUSTER_TAGS = ("Name", "eks:cluster-name", "aws:eks:cluster-name", "alpha.eksctl.io/cluster-name",
                "eksctl.cluster.k8s.io/v1alpha1/cluster-name", "cluster.k8s.amazonaws.com/name",
                "elbv2.k8s.aws/cluster", "KubernetesCluster", "aws:cloudformation:stack-name")


class AwsError(Exception):
    pass


def aws(*args, region=True):
    cmd = ["aws", *args, "--output", "json"] + (["--region", REGION] if region else [])
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=120)
    except subprocess.TimeoutExpired:
        raise AwsError("timeout after 120 s")
    if r.returncode != 0:
        msg = (r.stderr.strip().splitlines() or ["exit %d" % r.returncode])[-1]
        raise AwsError(msg[:200])
    return json.loads(r.stdout or "{}")


def not_found(err):
    s = str(err)
    return any(k in s for k in ("NotFound", "does not exist", "NoSuchEntity", "NoSuchBucket", "(404)"))


def name_ours(n):
    n = n or ""
    return n.startswith(P) or n.startswith("eksctl-" + P) or n.startswith("eks-cluster-sg-" + P)


def tags_of(item):
    raw = item.get("Tags") or item.get("TagSet") or item.get("tags") or []
    if isinstance(raw, dict):
        return raw
    return {t.get("Key"): t.get("Value") for t in raw}


def tags_ours(tags):
    if tags.get("Owner") == T and (tags.get("Purpose") == PURPOSE or tags.get("tw-poc") == TW_POC):
        return True
    if any(k.startswith("kubernetes.io/cluster/" + P) for k in tags):
        return True
    return any(name_ours(tags.get(k)) for k in CLUSTER_TAGS)


def report(kind, left, errors):
    if errors:
        print(f"FAIL {kind}: could not list ({'; '.join(sorted(set(errors)))})")
    if left:
        print(f"FAIL {kind} left: {' '.join(sorted(set(left)))}")
    elif not errors:
        print(f"PASS no {kind} of {WHO} in {REGION}" if kind not in GLOBAL else f"PASS no {kind} of {WHO} (global)")


GLOBAL = {"IAM roles", "IAM instance profiles", "S3 buckets"}

# --- one tag-index query: everything carrying Owner=<trainee>, any type (used as extra candidates, then confirmed)
def tagged_arns():
    out, token = [], None
    while True:
        args = ["resourcegroupstaggingapi", "get-resources", "--tag-filters", f"Key=Owner,Values={T}"]
        if token:
            args += ["--pagination-token", token]
        d = aws(*args)
        for m in d.get("ResourceTagMappingList", []):
            if tags_ours(tags_of(m)):
                out.append(m["ResourceARN"])
        token = d.get("PaginationToken")
        if not token:
            return out


# --- EC2 family: the same tag sweeps over each describe call; NAT gateways spell the option --filter
SWEEPS = [
    f"Name=tag:Owner,Values={T}",
    f"Name=tag:Name,Values={P}*",
    f"Name=tag-key,Values=kubernetes.io/cluster/{P}*",
    f"Name=tag:eks:cluster-name,Values={P}*",
    f"Name=tag:aws:eks:cluster-name,Values={P}*",
    f"Name=tag:alpha.eksctl.io/cluster-name,Values={P}*",
    f"Name=tag:cluster.k8s.amazonaws.com/name,Values={P}*",
    f"Name=tag:KubernetesCluster,Values={P}*",
    f"Name=tag:aws:cloudformation:stack-name,Values=eksctl-{P}*",
]
GONE = {"terminated", "deleted", "failed"}
EC2 = [
    # kind, describe op, filter option, list key, id key, state getter, extra sweeps (name/description), extra-match
    ("EC2 instances", "describe-instances", "--filters", "Reservations", "InstanceId",
     lambda i: (i.get("State") or {}).get("Name"), [], None),
    ("EBS volumes", "describe-volumes", "--filters", "Volumes", "VolumeId", lambda i: i.get("State"), [], None),
    ("ENIs", "describe-network-interfaces", "--filters", "NetworkInterfaces", "NetworkInterfaceId",
     lambda i: i.get("Status"), [f"Name=description,Values=*{P}*"], lambda i: P in (i.get("Description") or "")),
    ("NAT gateways", "describe-nat-gateways", "--filter", "NatGateways", "NatGatewayId", lambda i: i.get("State"),
     [], None),
    ("Elastic IPs", "describe-addresses", "--filters", "Addresses", "AllocationId", lambda i: None, [], None),
    ("VPCs", "describe-vpcs", "--filters", "Vpcs", "VpcId", lambda i: None, [], None),
    ("internet gateways", "describe-internet-gateways", "--filters", "InternetGateways", "InternetGatewayId",
     lambda i: None, [], None),
    ("security groups", "describe-security-groups", "--filters", "SecurityGroups", "GroupId", lambda i: None,
     [f"Name=group-name,Values={P}*", f"Name=group-name,Values=eksctl-{P}*",
      f"Name=group-name,Values=eks-cluster-sg-{P}*"], lambda i: name_ours(i.get("GroupName"))),
    ("launch templates", "describe-launch-templates", "--filters", "LaunchTemplates", "LaunchTemplateId",
     lambda i: None, [f"Name=launch-template-name,Values={P}*", f"Name=launch-template-name,Values=eksctl-{P}*"],
     lambda i: name_ours(i.get("LaunchTemplateName"))),
    # chapter 14: a flow log delivering into our log group or with our role is ours even without tags. None = one
    # unfiltered call (describe-flow-logs has no wildcard filter on the log group); only matching items are printed.
    ("VPC flow logs", "describe-flow-logs", "--filter", "FlowLogs", "FlowLogId", lambda i: None, [None],
     lambda i: name_ours(i.get("LogGroupName")) or name_ours((i.get("DeliverLogsPermissionArn") or "").rsplit("/", 1)[-1])
     or name_ours((i.get("LogDestination") or "").split(":")[-1])),
]


def ec2_items(d, key):
    if key == "Reservations":
        return [i for r in d.get("Reservations", []) for i in r.get("Instances", [])]
    return d.get(key, [])


def ec2_kind(spec):
    kind, op, opt, key, idk, state, extra, extra_match = spec
    left, errors = [], []
    for f in SWEEPS + extra:
        try:
            d = aws("ec2", op, *([opt, f] if f else []))
        except AwsError as e:
            errors.append(str(e))
            continue
        for i in ec2_items(d, key):
            if state(i) in GONE:
                continue
            if tags_ours(tags_of(i)) or (extra_match and extra_match(i)):
                name = tags_of(i).get("Name")
                left.append(i[idk] + (f"({name})" if name else ""))
    return kind, left, errors


def eks(arns):
    clusters, nodegroups, errors, lag = [], [], [], []
    try:
        names = [n for n in aws("eks", "list-clusters").get("clusters", []) if name_ours(n)]
    except AwsError as e:
        return [("EKS clusters", [], [str(e)]), ("EKS node groups", [], [str(e)])], lag
    names += [a.split(":cluster/")[1] for a in arns if ":eks:" in a and ":cluster/" in a]
    ng_errors = []
    for n in sorted(set(names)):
        try:
            c = aws("eks", "describe-cluster", "--name", n)["cluster"]
        except AwsError as e:
            if not_found(e):
                lag.append(f"EKS cluster {n}")
            else:
                errors.append(str(e))
            continue
        clusters.append(f"{n}({c.get('status')})")
        try:
            nodegroups += [f"{n}/{g}" for g in aws("eks", "list-nodegroups", "--cluster-name", n).get("nodegroups", [])]
        except AwsError as e:
            ng_errors.append(str(e))
    for a in arns:  # a node group the tag index still lists under a cluster we did not see
        if ":eks:" in a and ":nodegroup/" in a:
            c, g = a.split(":nodegroup/")[1].split("/")[:2]
            if f"{c}/{g}" in nodegroups:
                continue
            try:
                ng = aws("eks", "describe-nodegroup", "--cluster-name", c, "--nodegroup-name", g)["nodegroup"]
                nodegroups.append(f"{c}/{g}({ng.get('status')})")
            except AwsError as e:
                (lag.append(f"EKS node group {c}/{g}") if not_found(e) else ng_errors.append(str(e)))
    return [("EKS clusters", clusters, errors), ("EKS node groups", nodegroups, ng_errors)], lag


def load_balancers(arns):
    left, errors, lag = [], [], []
    try:
        for lb in aws("elbv2", "describe-load-balancers").get("LoadBalancers", []):
            if name_ours(lb.get("LoadBalancerName")):
                left.append(lb["LoadBalancerName"])
        for lb in aws("elb", "describe-load-balancers").get("LoadBalancerDescriptions", []):
            if name_ours(lb.get("LoadBalancerName")):
                left.append(lb["LoadBalancerName"])
        # Kubernetes names its load balancers itself (k8s-..., a1b2...): find them by the cluster tag. The tag
        # index is read for this one resource type; only matching items are printed.
        cands, token = [], None
        while True:
            args = ["resourcegroupstaggingapi", "get-resources", "--resource-type-filters",
                    "elasticloadbalancing:loadbalancer"]
            if token:
                args += ["--pagination-token", token]
            d = aws(*args)
            cands += [m["ResourceARN"] for m in d.get("ResourceTagMappingList", []) if tags_ours(tags_of(m))]
            token = d.get("PaginationToken")
            if not token:
                break
        cands += [a for a in arns if ":elasticloadbalancing:" in a and ":loadbalancer/" in a]
    except AwsError as e:
        return left, [str(e)], lag
    for a in sorted(set(cands)):
        name = a.split(":loadbalancer/")[1]
        try:
            if name.startswith(("app/", "net/", "gwy/")):
                aws("elbv2", "describe-load-balancers", "--load-balancer-arns", a)
                name = name.split("/")[1]
            else:
                aws("elb", "describe-load-balancers", "--load-balancer-names", name)
            left.append(name)
        except AwsError as e:
            (lag.append(f"load balancer {name}") if not_found(e) else errors.append(str(e)))
    return left, errors, lag


def log_groups(arns):
    left, errors, lag = [], [], []
    try:
        d = aws("logs", "describe-log-groups", "--log-group-name-pattern", P)
        left += [g["logGroupName"] for g in d.get("logGroups", []) if P in g["logGroupName"]]
    except AwsError as e:
        errors.append(str(e))
    for a in arns:
        if ":logs:" in a and ":log-group:" in a:
            n = a.split(":log-group:")[1].removesuffix(":*")
            if n in left:
                continue
            try:
                d = aws("logs", "describe-log-groups", "--log-group-name-prefix", n)
                if any(g["logGroupName"] == n for g in d.get("logGroups", [])):
                    left.append(n)
                else:
                    lag.append(f"log group {n}")
            except AwsError as e:
                errors.append(str(e))
    return left, errors, lag


STACK_ALIVE = ["CREATE_IN_PROGRESS", "CREATE_FAILED", "CREATE_COMPLETE", "ROLLBACK_IN_PROGRESS", "ROLLBACK_FAILED",
               "ROLLBACK_COMPLETE", "DELETE_IN_PROGRESS", "DELETE_FAILED", "UPDATE_IN_PROGRESS",
               "UPDATE_COMPLETE_CLEANUP_IN_PROGRESS", "UPDATE_COMPLETE", "UPDATE_FAILED", "UPDATE_ROLLBACK_IN_PROGRESS",
               "UPDATE_ROLLBACK_FAILED", "UPDATE_ROLLBACK_COMPLETE_CLEANUP_IN_PROGRESS", "UPDATE_ROLLBACK_COMPLETE",
               "REVIEW_IN_PROGRESS", "IMPORT_IN_PROGRESS", "IMPORT_COMPLETE", "IMPORT_ROLLBACK_IN_PROGRESS",
               "IMPORT_ROLLBACK_FAILED", "IMPORT_ROLLBACK_COMPLETE"]


def stacks(arns):
    left, errors, lag = [], [], []
    try:
        d = aws("cloudformation", "list-stacks", "--stack-status-filter", *STACK_ALIVE)
        left += [f"{s['StackName']}({s['StackStatus']})" for s in d.get("StackSummaries", [])
                 if name_ours(s["StackName"]) and s["StackStatus"] != "DELETE_COMPLETE"]
    except AwsError as e:
        errors.append(str(e))
    seen = {x.split("(")[0] for x in left}
    for a in arns:
        if ":cloudformation:" in a and ":stack/" in a:
            n = a.split(":stack/")[1].split("/")[0]
            if n in seen:
                continue
            try:
                s = aws("cloudformation", "describe-stacks", "--stack-name", a)["Stacks"][0]
                if s["StackStatus"] == "DELETE_COMPLETE":
                    lag.append(f"stack {n}")
                else:
                    left.append(f"{n}({s['StackStatus']})")
            except AwsError as e:
                (lag.append(f"stack {n}") if not_found(e) else errors.append(str(e)))
    return left, errors, lag


def s3(arns):
    left, errors, lag = [], [], []
    try:
        d = aws("s3api", "list-buckets", "--prefix", P, region=False)
        left += [b["Name"] for b in d.get("Buckets", []) if name_ours(b["Name"])]
    except AwsError as e:
        errors.append(str(e))
    for a in arns:
        if a.startswith("arn:aws:s3:::"):
            n = a.split(":::")[1]
            if n in left:
                continue
            try:
                aws("s3api", "head-bucket", "--bucket", n, region=False)
                left.append(n)
            except AwsError as e:
                (lag.append(f"bucket {n}") if not_found(e) else errors.append(str(e)))
    return left, errors, lag


def ecr(arns):
    # chapter 12: the images pushed for the cluster. Repository names start with the prefix; the tag index adds any
    # tagged repository with another name, confirmed by its own describe call.
    left, errors, lag = [], [], []
    try:
        d = aws("ecr", "describe-repositories")
        left += [r["repositoryName"] for r in d.get("repositories", []) if name_ours(r["repositoryName"])]
    except AwsError as e:
        errors.append(str(e))
    for a in arns:
        if ":ecr:" in a and ":repository/" in a:
            n = a.split(":repository/")[1]
            if n in left:
                continue
            try:
                aws("ecr", "describe-repositories", "--repository-names", n)
                left.append(n)
            except AwsError as e:
                (lag.append(f"ECR repository {n}") if not_found(e) else errors.append(str(e)))
    return left, errors, lag


def iam(op, key, namek):
    try:
        d = aws("iam", op, region=False)
    except AwsError as e:
        return [], [str(e)]
    # An instance profile is ours by its own name or by the role inside it: EKS managed node groups create their
    # instance profile under a generated name (eks-...) around our node role.
    return [r[namek] for r in d.get(key, []) if name_ours(r[namek])
            or any(name_ours(x.get("RoleName")) for x in r.get("Roles", []))], []


def asgs():
    # EKS managed node groups run in an Auto Scaling group it names eks-<nodegroup>-<id> and tags with the cluster.
    # describe-auto-scaling-groups has no wildcard tag filter, so the region's groups are read and only matching
    # ones are printed.
    try:
        d = aws("autoscaling", "describe-auto-scaling-groups")
    except AwsError as e:
        return "Auto Scaling groups", [], [str(e)]
    left = [g["AutoScalingGroupName"] for g in d.get("AutoScalingGroups", [])
            if P in g["AutoScalingGroupName"] or tags_ours(tags_of(g))]
    return "Auto Scaling groups", left, []


def main():
    try:
        arns = tagged_arns()
        tag_err = None
    except AwsError as e:
        arns, tag_err = [], str(e)
    with ThreadPoolExecutor(max_workers=8) as pool:
        ec2_res = list(pool.map(ec2_kind, EC2))
        f_asg = pool.submit(asgs)
        f_eks = pool.submit(eks, arns)
        f_lb = pool.submit(load_balancers, arns)
        f_logs = pool.submit(log_groups, arns)
        f_cfn = pool.submit(stacks, arns)
        f_s3 = pool.submit(s3, arns)
        f_ecr = pool.submit(ecr, arns)
        f_roles = pool.submit(iam, "list-roles", "Roles", "RoleName")
        f_prof = pool.submit(iam, "list-instance-profiles", "InstanceProfiles", "InstanceProfileName")
    eks_res, lag = f_eks.result()
    for kind, left, errors in eks_res:
        report(kind, left, errors)
    for kind, left, errors in ec2_res + [f_asg.result()]:
        report(kind, left, errors)
    for kind, fut in (("load balancers", f_lb), ("CloudWatch log groups", f_logs),
                      ("CloudFormation stacks", f_cfn), ("S3 buckets", f_s3), ("ECR repositories", f_ecr)):
        left, errors, l2 = fut.result()
        lag += l2
        report(kind, left, errors)
    for kind, fut in (("IAM roles", f_roles), ("IAM instance profiles", f_prof)):
        report(kind, *fut.result())
    if tag_err:
        print(f"FAIL tag index (resourcegroupstaggingapi get-resources Owner={T}): could not read ({tag_err})")
    else:
        print(f"PASS tag index read: {len(arns)} ARN(s) tagged Owner={T}, each checked by its own describe call above")
    covered = (":eks:", ":logs:", ":cloudformation:", "arn:aws:s3:::", ":elasticloadbalancing:", ":ec2:", ":autoscaling:", ":ecr:")
    other = [a for a in arns if not any(c in a for c in covered)
             and not (":iam::" in a and name_ours(a.rsplit("/", 1)[-1]))]  # our-named IAM: the name checks above
    if other:  # a type this script has no describe call for: name it, cannot confirm it still exists
        print(f"FAIL other resources tagged Owner={T} (type not covered above; delete or confirm by hand): "
              + " ".join(sorted(other)))
    for x in lag:
        print(f"INFO {x}: listed by the tag index but its own describe call says it is gone (index lag, not a leftover)")


if __name__ == "__main__":
    main()
