#!/usr/bin/env python3
"""Offline self-test of scripts/aws/*.sh: no AWS account, no network. Run: python3 scripts/aws/test/selftest.py

The scripts run unchanged against scripts/aws/test/fake-aws (put first on PATH as `aws`), fed with fixtures built
here. The base account holds only OTHER people's resources (another trainee t02, a trainee t011 whose name shares the
first characters, a production cluster, an Owner=t01 instance without the course Purpose); verify-empty must PASS on
it and must not print any of them. Then each case adds ONE leftover of t01 and verify-empty must FAIL naming it
(mutation-style: the check is shown to detect each resource type, not only to pass). Also: a failed API call must
FAIL (an unreadable type is not an empty one), a tag-index entry whose describe says gone must not FAIL, expired
credentials stop check-clean, check-credentials compares the account, and every call the scripts made is a read.
"""
import copy
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "../../.."))
ACCT = "111122223333"
C = "tw-mile-t01-c11"
ARN = f"arn:aws:eks:us-east-1:{ACCT}:cluster"


def tags(d=None, **kv):
    return [{"Key": k, "Value": v} for k, v in {**(d or {}), **kv}.items()]


OURS = tags(Owner="t01", Purpose="truewatch-lab-middle-mile")

BASE = {
    "sts__get-caller-identity__text": {"Account": ACCT, "[Account,Arn]": f"{ACCT}\tarn:aws:sts::{ACCT}:assumed-role/Lab/me"},
    "ec2__describe-availability-zones__text": {"AvailabilityZones[?State==`available`].ZoneName":
                                               "us-east-1a\tus-east-1b\tus-east-1c"},
    "ec2__describe-instance-type-offerings__text": {"InstanceTypeOfferings[].Location": "us-east-1a\tus-east-1b"},
    "eks__list-clusters": {"clusters": ["prod-api", "tw-mile-t02-c11", "tw-mile-t011-c11"]},
    "eks__describe-cluster": {"__by__": {"--name": {}}},
    "eks__list-nodegroups": {"__by__": {"--cluster-name": {}}},
    "ec2__describe-instances": {"Reservations": [{"Instances": [
        {"InstanceId": "i-other1", "State": {"Name": "running"}, "Tags": tags(Owner="alice", Purpose="x")},
        {"InstanceId": "i-other2", "State": {"Name": "running"}, "Tags": tags(Owner="t01", Purpose="something-else")},
        {"InstanceId": "i-other3", "State": {"Name": "running"}, "Tags": tags({"eks:cluster-name": "tw-mile-t02-c11"})},
    ]}]},
    "ec2__describe-volumes": {"Volumes": [{"VolumeId": "vol-other", "State": "in-use",
                                           "Tags": tags({"kubernetes.io/cluster/tw-mile-t011-c11": "owned"})}]},
    "ec2__describe-network-interfaces": {"NetworkInterfaces": [
        {"NetworkInterfaceId": "eni-other", "Status": "in-use", "Description": "Amazon EKS prod-api", "TagSet": []}]},
    "ec2__describe-nat-gateways": {"NatGateways": [{"NatGatewayId": "nat-other", "State": "available", "Tags": []}]},
    "ec2__describe-addresses": {"Addresses": [{"AllocationId": "eipalloc-other", "Tags": tags(Name="prod-eip")}]},
    "ec2__describe-vpcs": {"Vpcs": [{"VpcId": "vpc-other", "Tags": tags(Name="tw-mile-t02-c11-vpc")}]},
    "ec2__describe-internet-gateways": {"InternetGateways": [{"InternetGatewayId": "igw-other", "Tags": []}]},
    "ec2__describe-security-groups": {"SecurityGroups": [
        {"GroupId": "sg-other", "GroupName": "eks-cluster-sg-prod-api-1", "Tags": []}]},
    "ec2__describe-launch-templates": {"LaunchTemplates": [
        {"LaunchTemplateId": "lt-other", "LaunchTemplateName": "eksctl-prod-api-nodegroup-ng", "Tags": []}]},
    "elbv2__describe-load-balancers": {"__default__": {"LoadBalancers": [{"LoadBalancerName": "k8s-prod-web"}]},
                                       "__by__": {"--load-balancer-arns": {}}},
    "elb__describe-load-balancers": {"__default__": {"LoadBalancerDescriptions": []},
                                     "__by__": {"--load-balancer-names": {}}},
    "resourcegroupstaggingapi__get-resources": {
        "__default__": {"ResourceTagMappingList": [
            {"ResourceARN": f"arn:aws:ec2:us-east-1:{ACCT}:instance/i-other2",
             "Tags": tags(Owner="t01", Purpose="something-else")}]},
        "__by__": {"--resource-type-filters": {"elasticloadbalancing:loadbalancer": {"ResourceTagMappingList": [
            {"ResourceARN": f"arn:aws:elasticloadbalancing:us-east-1:{ACCT}:loadbalancer/net/k8s-prod-web/1",
             "Tags": tags({"kubernetes.io/cluster/prod-api": "owned"})}]}}}},
    "logs__describe-log-groups": {"logGroups": [{"logGroupName": "/aws/eks/prod-api/cluster"}]},
    "cloudformation__list-stacks": {"StackSummaries": [
        {"StackName": "eksctl-prod-api-cluster", "StackStatus": "CREATE_COMPLETE"},
        {"StackName": f"eksctl-{C}-cluster", "StackStatus": "DELETE_COMPLETE"}]},
    "cloudformation__describe-stacks": {"__by__": {"--stack-name": {}}},
    "s3api__list-buckets": {"Buckets": [{"Name": "prod-logs"}]},
    "s3api__head-bucket": {"__by__": {"--bucket": {}}},
    "iam__list-roles": {"Roles": [{"RoleName": "eksctl-prod-api-cluster-ServiceRole-ABC"},
                                  {"RoleName": "AWSServiceRoleForAmazonEKS"}]},
    "iam__list-instance-profiles": {"InstanceProfiles": [{"InstanceProfileName": "prod-node"},
        {"InstanceProfileName": "eks-other1", "Roles": [{"RoleName": "tw-mile-t02-c11-node-role"}]}]},
    "autoscaling__describe-auto-scaling-groups": {"AutoScalingGroups": [
        {"AutoScalingGroupName": "eks-prod-ng-1a2b", "Tags": [{"Key": "eks:cluster-name", "Value": "prod-api"}]},
        {"AutoScalingGroupName": "eks-tw-mile-t02-c11-ng1-3c4d", "Tags": []}]},
    # chapter 12-14 types: other people's ECR repositories and flow logs
    "ecr__describe-repositories": {"__default__": {"repositories": [{"repositoryName": "prod-api-images"},
                                                                    {"repositoryName": "tw-mile-t02-c12-flowports"}]},
                                   "__by__": {"--repository-names": {}}},
    "ec2__describe-flow-logs": {"FlowLogs": [
        {"FlowLogId": "fl-other1", "LogGroupName": "prod-vpc-flows", "Tags": []},
        {"FlowLogId": "fl-other2", "LogGroupName": "tw-mile-t02-c14-flowlogs",
         "DeliverLogsPermissionArn": f"arn:aws:iam::{ACCT}:role/tw-mile-t02-c14-flowlogs-role",
         "Tags": tags(Owner="t02", Purpose="truewatch-lab-middle-mile")}]},
}
OTHER_IDS = ["prod-api", "tw-mile-t02", "tw-mile-t011", "i-other", "vol-other", "eni-other", "nat-other",
             "eipalloc-other", "vpc-other", "igw-other", "sg-other", "lt-other", "k8s-prod-web", "prod-logs",
             "AWSServiceRole", "prod-node", "eks-other1", "eks-prod-ng", "fl-other", "prod-api-images"]
C12 = "tw-mile-t01-c12"


def add(fx, key, item, path):
    """Append item to fx[key] at path (list of keys), creating nothing else."""
    node = fx[key]
    for k in path[:-1]:
        node = node[k]
    node[path[-1]].append(item)


def m_cluster(fx):
    fx["eks__list-clusters"]["clusters"].append(C)
    fx["eks__describe-cluster"]["__by__"]["--name"][C] = {"cluster": {"name": C, "status": "ACTIVE"}}
    fx["eks__list-nodegroups"]["__by__"]["--cluster-name"][C] = {"nodegroups": ["ng1"]}


def m_instance(state):
    def f(fx):
        add(fx, "ec2__describe-instances", {"InstanceId": "i-ours", "State": {"Name": state},
                                            "Tags": tags({"eks:cluster-name": C})}, ["Reservations", 0, "Instances"])
    return f


def m_nat(state):
    def f(fx):
        add(fx, "ec2__describe-nat-gateways", {"NatGatewayId": "nat-ours", "State": state, "Tags": OURS}, ["NatGateways"])
    return f


def m_lb(fx):
    fx["elbv2__describe-load-balancers"]["__default__"]["LoadBalancers"].append({"LoadBalancerName": "k8s-ours-web"})
    a = f"arn:aws:elasticloadbalancing:us-east-1:{ACCT}:loadbalancer/net/k8s-ours-web/2"
    fx["resourcegroupstaggingapi__get-resources"]["__by__"]["--resource-type-filters"][
        "elasticloadbalancing:loadbalancer"]["ResourceTagMappingList"].append(
        {"ResourceARN": a, "Tags": tags({f"kubernetes.io/cluster/{C}": "owned"})})
    fx["elbv2__describe-load-balancers"]["__by__"]["--load-balancer-arns"][a] = {"LoadBalancers": [{}]}


def m_tagged(arn):
    def f(fx):
        fx["resourcegroupstaggingapi__get-resources"]["__default__"]["ResourceTagMappingList"].append(
            {"ResourceARN": arn, "Tags": OURS})
    return f


# (case name, mutation, expected FAIL substring or None for PASS)
LEFTOVERS = [
    ("EKS cluster + node group", m_cluster, f"FAIL EKS clusters left: {C}(ACTIVE)"),
    ("EKS node group line", m_cluster, f"FAIL EKS node groups left: {C}/ng1"),
    ("EC2 instance (eks:cluster-name tag)", m_instance("running"), "FAIL EC2 instances left: i-ours"),
    ("EC2 instance stopped still counts", m_instance("stopped"), "FAIL EC2 instances left: i-ours"),
    ("EBS volume (CSI cluster tag key)", lambda fx: add(fx, "ec2__describe-volumes", {
        "VolumeId": "vol-ours", "State": "available", "Tags": tags({f"kubernetes.io/cluster/{C}": "owned"})},
        ["Volumes"]), "FAIL EBS volumes left: vol-ours"),
    ("ENI (EKS description, no tags)", lambda fx: add(fx, "ec2__describe-network-interfaces", {
        "NetworkInterfaceId": "eni-ours", "Status": "in-use", "Description": f"Amazon EKS {C}", "TagSet": []},
        ["NetworkInterfaces"]), "FAIL ENIs left: eni-ours"),
    ("NAT gateway (Owner+Purpose)", m_nat("available"), "FAIL NAT gateways left: nat-ours"),
    ("Elastic IP (eksctl cluster tag)", lambda fx: add(fx, "ec2__describe-addresses", {
        "AllocationId": "eipalloc-ours", "Tags": tags({"alpha.eksctl.io/cluster-name": C})}, ["Addresses"]),
     "FAIL Elastic IPs left: eipalloc-ours"),
    ("VPC (CloudFormation stack tag)", lambda fx: add(fx, "ec2__describe-vpcs", {
        "VpcId": "vpc-ours", "Tags": tags({"aws:cloudformation:stack-name": f"eksctl-{C}-cluster"})}, ["Vpcs"]),
     "FAIL VPCs left: vpc-ours"),
    ("internet gateway (Owner+tw-poc)", lambda fx: add(fx, "ec2__describe-internet-gateways", {
        "InternetGatewayId": "igw-ours", "Tags": tags({"Owner": "t01", "tw-poc": "mile-week3"})}, ["InternetGateways"]),
     "FAIL internet gateways left: igw-ours"),
    ("security group (EKS name, no tags)", lambda fx: add(fx, "ec2__describe-security-groups", {
        "GroupId": "sg-ours", "GroupName": f"eks-cluster-sg-{C}-123", "Tags": []}, ["SecurityGroups"]),
     "FAIL security groups left: sg-ours"),
    ("launch template (eksctl name)", lambda fx: add(fx, "ec2__describe-launch-templates", {
        "LaunchTemplateId": "lt-ours", "LaunchTemplateName": f"eksctl-{C}-nodegroup-ng1", "Tags": []},
        ["LaunchTemplates"]), "FAIL launch templates left: lt-ours"),
    ("load balancer named by Kubernetes (cluster tag)", m_lb, "FAIL load balancers left: k8s-ours-web"),
    ("CloudWatch log group", lambda fx: add(fx, "logs__describe-log-groups", {
        "logGroupName": f"/aws/eks/{C}/cluster"}, ["logGroups"]), f"FAIL CloudWatch log groups left: /aws/eks/{C}/cluster"),
    ("CloudFormation stack DELETE_FAILED", lambda fx: add(fx, "cloudformation__list-stacks", {
        "StackName": f"eksctl-{C}-nodegroup-ng1", "StackStatus": "DELETE_FAILED"}, ["StackSummaries"]),
     f"FAIL CloudFormation stacks left: eksctl-{C}-nodegroup-ng1(DELETE_FAILED)"),
    ("S3 bucket", lambda fx: add(fx, "s3api__list-buckets", {"Name": "tw-mile-t01-logs"}, ["Buckets"]),
     "FAIL S3 buckets left: tw-mile-t01-logs"),
    ("IAM role (eksctl name)", lambda fx: add(fx, "iam__list-roles", {
        "RoleName": f"eksctl-{C}-cluster-ServiceRole-XYZ"}, ["Roles"]), "FAIL IAM roles left: eksctl-"),
    ("IAM instance profile", lambda fx: add(fx, "iam__list-instance-profiles", {
        "InstanceProfileName": f"eksctl-{C}-nodegroup-ng1-NodeInstanceProfile"}, ["InstanceProfiles"]),
     "FAIL IAM instance profiles left: eksctl-"),
    ("IAM role (course name, aws CLI path)", lambda fx: add(fx, "iam__list-roles", {
        "RoleName": f"{C}-cluster-role"}, ["Roles"]), f"FAIL IAM roles left: {C}-cluster-role"),
    ("instance profile EKS named eks-..., holding our node role", lambda fx: add(fx, "iam__list-instance-profiles", {
        "InstanceProfileName": "eks-ours1", "Roles": [{"RoleName": f"{C}-node-role"}]}, ["InstanceProfiles"]),
     "FAIL IAM instance profiles left: eks-ours1"),
    ("cluster security group EKS created (only its aws:eks:cluster-name tag)", lambda fx: add(
        fx, "ec2__describe-security-groups", {"GroupId": "sg-ekscl", "GroupName": "sg-generated-name",
                                              "Tags": tags({"aws:eks:cluster-name": C})}, ["SecurityGroups"]),
     "FAIL security groups left: sg-ekscl"),
    ("Auto Scaling group of the node group (EKS name)", lambda fx: add(
        fx, "autoscaling__describe-auto-scaling-groups", {"AutoScalingGroupName": f"eks-{C}-ng1-9f8e", "Tags": []},
        ["AutoScalingGroups"]), f"FAIL Auto Scaling groups left: eks-{C}-ng1-9f8e"),
    ("Auto Scaling group found by its cluster tag", lambda fx: add(
        fx, "autoscaling__describe-auto-scaling-groups", {"AutoScalingGroupName": "asg-x",
                                                          "Tags": [{"Key": "eks:cluster-name", "Value": C}]},
        ["AutoScalingGroups"]), "FAIL Auto Scaling groups left: asg-x"),
    ("tagged resource of an uncovered type", m_tagged(f"arn:aws:kms:us-east-1:{ACCT}:key/abc"),
     "FAIL other resources tagged Owner=t01"),
    # chapter 12: the ECR repositories and the Kafka volume made by the EBS CSI driver (StorageClass tags)
    ("ECR repository (course name)", lambda fx: fx["ecr__describe-repositories"]["__default__"]["repositories"].append(
        {"repositoryName": f"{C12}-flowports"}), f"FAIL ECR repositories left: {C12}-flowports"),
    ("ECR repository found only by the tag index", lambda fx: (
        m_tagged(f"arn:aws:ecr:us-east-1:{ACCT}:repository/renamed-repo")(fx),
        fx["ecr__describe-repositories"]["__by__"]["--repository-names"].__setitem__("renamed-repo", {"repositories": [{}]})),
     "FAIL ECR repositories left: renamed-repo"),
    ("EBS volume of the Kafka PVC (StorageClass tags only)", lambda fx: add(fx, "ec2__describe-volumes", {
        "VolumeId": "vol-kafka", "State": "available",
        "Tags": tags(Owner="t01", Purpose="truewatch-lab-middle-mile", Name=f"{C12}-kafka")}, ["Volumes"]),
     "FAIL EBS volumes left: vol-kafka"),
    # chapter 14: flow logs, by tag, or untagged but delivering into our log group / with our role
    ("VPC flow log (Owner+Purpose)", lambda fx: add(fx, "ec2__describe-flow-logs", {
        "FlowLogId": "fl-ours1", "LogGroupName": "x", "Tags": OURS}, ["FlowLogs"]), "FAIL VPC flow logs left: fl-ours1"),
    ("VPC flow log untagged, into our log group", lambda fx: add(fx, "ec2__describe-flow-logs", {
        "FlowLogId": "fl-ours2", "LogGroupName": "tw-mile-t01-c14-flowlogs", "Tags": []}, ["FlowLogs"]),
     "FAIL VPC flow logs left: fl-ours2"),
    ("VPC flow log untagged, with our delivery role", lambda fx: add(fx, "ec2__describe-flow-logs", {
        "FlowLogId": "fl-ours3", "LogGroupName": "elsewhere",
        "DeliverLogsPermissionArn": f"arn:aws:iam::{ACCT}:role/tw-mile-t01-c14-flowlogs-role", "Tags": []}, ["FlowLogs"]),
     "FAIL VPC flow logs left: fl-ours3"),
    ("CloudWatch log group of chapter 14", lambda fx: add(fx, "logs__describe-log-groups", {
        "logGroupName": "tw-mile-t01-c14-flowlogs"}, ["logGroups"]), "FAIL CloudWatch log groups left: tw-mile-t01-c14-flowlogs"),
    ("IAM role of the EBS CSI driver", lambda fx: add(fx, "iam__list-roles", {"RoleName": f"{C12}-ebs-csi-role"}, ["Roles"]),
     f"FAIL IAM roles left: {C12}-ebs-csi-role"),
    ("ECR tag-index lag (describe says gone)", m_tagged(f"arn:aws:ecr:us-east-1:{ACCT}:repository/{C12}-nfs"), None),
    # controls that must stay PASS
    ("terminated instance is not a leftover", m_instance("terminated"), None),
    ("deleted NAT gateway is not a leftover", m_nat("deleted"), None),
    ("tag-index lag: cluster ARN listed, describe says gone", m_tagged(f"{ARN}/{C}"), None),
]

results = []


def run(script, fx, env_extra=None, args=()):
    d = tempfile.mkdtemp(prefix="aws-selftest-")
    try:
        bindir = os.path.join(d, "bin")
        os.mkdir(bindir)
        shutil.copy(os.path.join(HERE, "fake-aws"), os.path.join(bindir, "aws"))
        os.chmod(os.path.join(bindir, "aws"), 0o755)
        with open(os.path.join(bindir, "kubectl"), "w") as k:
            k.write("#!/bin/sh\necho 'NAME STATUS'; echo 'ip-fake Ready'\n")
        os.chmod(os.path.join(bindir, "kubectl"), 0o755)
        fxdir = os.path.join(d, "fx")
        os.mkdir(fxdir)
        for k, v in fx.items():
            json.dump(v, open(os.path.join(fxdir, k + ".json"), "w"))
        log = os.path.join(d, "calls.log")
        open(log, "w").close()
        env = {"PATH": bindir + ":/usr/bin:/bin", "HOME": d, "TRAINEE": "t01", "AWS_REGION": "us-east-1",
               "FAKE_AWS_DIR": fxdir, "FAKE_AWS_LOG": log, "LANG": "C", "AWS_CLI_PIN": "0.0.0-fake",
               "AWS_STATE": os.path.join(d, "state"), "KUBECTL": os.path.join(bindir, "kubectl")}
        env.update(env_extra or {})
        r = subprocess.run(["bash", os.path.join(REPO, "scripts/aws", script), *args], env=env, capture_output=True,
                           text=True, timeout=120)
        calls = open(log).read().splitlines()
        return r.returncode, r.stdout + r.stderr, calls
    finally:
        shutil.rmtree(d)


def check(name, ok, detail=""):
    results.append(ok)
    print(("PASS " if ok else "FAIL ") + name + ("" if ok else f"\n{detail}"))


all_calls = []
code, out, calls = run("verify-empty.sh", BASE)
all_calls += calls
check("base (only other people's resources): verify-empty RESULT PASS, exit 0",
      code == 0 and "RESULT PASS verify-empty t01" in out, out)
leaked = [i for i in OTHER_IDS if i in out]
check("base: no other person's resource printed", not leaked, f"printed: {leaked}\n{out}")
n_pass = sum(1 for line in out.splitlines() if line.startswith("PASS no "))
check(f"base: one PASS line per resource type ({n_pass}, want 20)", n_pass == 20, out)

for name, mut, want in LEFTOVERS:
    fx = copy.deepcopy(BASE)
    mut(fx)
    code, out, calls = run("verify-empty.sh", fx)
    all_calls += calls
    if want:
        check(f"leftover {name}: '{want}' and RESULT FAIL, exit 1",
              code == 1 and want in out and "RESULT FAIL verify-empty" in out, out)
    else:
        check(f"control {name}: RESULT PASS", code == 0 and "RESULT PASS" in out, out)
    if name.startswith("tag-index lag"):
        check("lag case prints an INFO line naming the cluster", f"INFO EKS cluster {C}" in out, out)

code, out, calls = run("verify-empty.sh", BASE, {"FAKE_AWS_FAIL": "ec2 describe-volumes"})
all_calls += calls
check("API error on one type: 'FAIL EBS volumes: could not list' and RESULT FAIL",
      code == 1 and "FAIL EBS volumes: could not list" in out and "PASS no EBS volumes" not in out, out)
code, out, calls = run("check-clean.sh", BASE, {"FAKE_AWS_FAIL": "sts get-caller-identity"})
all_calls += calls
check("expired credentials: check-clean stops with RESULT FAIL before any inventory",
      code == 1 and "FAIL AWS credentials do not answer" in out and "PASS no " not in out, out)
code, out, calls = run("check-clean.sh", BASE)
all_calls += calls
check("check-clean on base: RESULT PASS", code == 0 and "RESULT PASS check-clean t01 in us-east-1" in out, out)
code, out, calls = run("check-credentials.sh", BASE, {"EXPECT_ACCOUNT": ACCT})
all_calls += calls
check("check-credentials, right account: RESULT PASS with account and node-type lines",
      code == 0 and f"account is EXPECT_ACCOUNT {ACCT}" in out and "t4g.small offered in 2 zones" in out, out)
code, out, calls = run("check-credentials.sh", BASE, {"EXPECT_ACCOUNT": "999999999999"})
all_calls += calls
check("check-credentials, wrong account: FAIL and RESULT FAIL", code == 1 and "is not EXPECT_ACCOUNT" in out, out)
code, out, calls = run("check-clean.sh", BASE, {"EXPECT_ACCOUNT": "999999999999"})
all_calls += calls
check("check-clean, wrong account: stops with RESULT FAIL", code == 1 and "not EXPECT_ACCOUNT" in out, out)

# ---- scripts/aws/eks-updown.sh against the fake: what it would write, and that it refuses what is not ours
READ = ("describe-", "list-", "get-", "head-", "wait", "update-kubeconfig")


def writes_of(calls):
    out = []
    for c in calls:
        w = c.split()
        if w[0] == "--region":
            w = w[2:]
        if len(w) >= 2 and not w[1].startswith(READ) and w[0] != "--version":
            out.append(w)
    return out


UP = {
    "sts__get-caller-identity__text": BASE["sts__get-caller-identity__text"],
    "ec2__describe-vpcs__text": {"Vpcs[0].VpcId": "vpc-default"},
    "ec2__describe-subnets__text": {"Subnets[].[SubnetId,AvailabilityZone,AvailabilityZoneId]":
        "subnet-a\tus-east-1a\tuse1-az1\nsubnet-e\tus-east-1e\tuse1-az3\nsubnet-b\tus-east-1b\tuse1-az2\n"
        "subnet-c\tus-east-1c\tuse1-az4"},
    "ec2__describe-instance-type-offerings__text": {"InstanceTypeOfferings[].Location": "us-east-1a\tus-east-1b\tus-east-1e"},
    "iam__get-role": {"__by__": {"--role-name": {}}},
    "ec2__describe-launch-templates": {"__by__": {"--launch-template-names": {}}},
    "eks__describe-cluster__text": {"__by__": {"--name": {}}},
    "eks__describe-nodegroup": {"__by__": {"--nodegroup-name": {}}},
}
code, out, calls = run("eks-updown.sh", UP, args=["up"])
w = writes_of(calls)
ops_w = [" ".join(x[:2]) for x in w]
want = ["iam create-role", "iam attach-role-policy", "iam create-role", "iam attach-role-policy",
        "iam attach-role-policy", "iam attach-role-policy", "ec2 create-launch-template", "eks create-cluster",
        "eks create-nodegroup"]
check("updown up (fresh account): exit 0, kubectl shows the node", code == 0 and "ip-fake Ready" in out, out)
check(f"updown up: writes exactly roles x2, policies x4, launch template, cluster, node group ({len(w)} writes)",
      ops_w == want, "\n".join(ops_w) + "\n" + out)
names = [x[x.index(o) + 1] for x in w for o in ("--role-name", "--launch-template-name", "--name", "--nodegroup-name")
         if o in x]
check(f"updown up: every created name starts with {C} ({len(names)} names)",
      names and all(n.startswith(C) for n in names), str(names))
cc = next((" ".join(x) for x in w if x[1] == "create-cluster"), "")
check("updown up: cluster in default subnets a,b (az3 and the zone without t4g.small skipped), standard support only",
      "subnetIds=subnet-a,subnet-b," in cc and "supportType=STANDARD" in cc and "--kubernetes-version 1.35" in cc, cc)
check("updown up: tags Owner/Purpose/tw-poc on cluster, node group, roles and launch template",
      w and all("Owner=t01" in " ".join(x) or '"Owner","Value":"t01"' in " ".join(x) or "Value=t01" in " ".join(x)
          for x in w if x[1].startswith("create-")), "\n".join(" ".join(x) for x in w))

fx = copy.deepcopy(UP)
fx["iam__get-role"] = {"__by__": {"--role-name": {f"{C}-cluster-role": {"Role": {}}}}}
fx["iam__list-role-tags__text"] = {"Tags[?Key=='Owner'].Value": "alice"}
code, out, calls = run("eks-updown.sh", fx, args=["up"])
check("updown up: a same-named role owned by someone else stops it before any write",
      code == 1 and not writes_of(calls) and "not ours" in out, out)

DOWN = {
    "sts__get-caller-identity__text": BASE["sts__get-caller-identity__text"],
    "eks__describe-cluster__text": {"__by__": {"--name": {C: {"cluster.tags.Owner": "t01"}}}},
    "eks__describe-nodegroup": {"__by__": {"--nodegroup-name": {f"{C}-ng1": {"nodegroup": {}}}}},
    "ec2__describe-launch-templates__text": {"__by__": {"--launch-template-names": {
        f"{C}-lt": {"LaunchTemplates[0].Tags[?Key=='Owner'].Value": "t01"}}}},
    "iam__get-role": {"__by__": {"--role-name": {f"{C}-cluster-role": {}, f"{C}-node-role": {}}}},
    "iam__list-role-tags__text": {"Tags[?Key=='Owner'].Value": "t01"},
    "iam__list-attached-role-policies__text": {"AttachedPolicies[].PolicyArn": "arn:aws:iam::aws:policy/AmazonEKSClusterPolicy"},
    "iam__list-instance-profiles-for-role__text": {"InstanceProfiles[].InstanceProfileName": ""},
}
code, out, calls = run("eks-updown.sh", DOWN, args=["down"])
w = writes_of(calls)
ops_w = [" ".join(x[:2]) for x in w]
want = ["eks delete-nodegroup", "eks delete-cluster", "ec2 delete-launch-template", "iam detach-role-policy",
        "iam delete-role", "iam detach-role-policy", "iam delete-role"]
check("updown down: node group, cluster, launch template, then both roles (policies detached first)",
      code == 0 and ops_w == want, "\n".join(ops_w) + "\n" + out)
# 2026-12-04 real run: delete-cluster failed, its error was thrown away (>/dev/null 2>&1 || true) and the run went on.
code, out, calls = run("eks-updown.sh", DOWN, env_extra={"FAKE_AWS_FAIL": "eks delete-cluster"}, args=["down"])
ops_w = [" ".join(x[:2]) for x in writes_of(calls)]
check("updown down: a failing delete-cluster stops with its error, nothing deleted after it",
      code == 1 and "AccessDenied" in out and ops_w == ["eks delete-nodegroup", "eks delete-cluster"],
      "\n".join(ops_w) + "\n" + out)
fx = copy.deepcopy(DOWN)
fx["eks__describe-cluster__text"] = {"__by__": {"--name": {C: {"cluster.tags.Owner": "alice"}}}}
code, out, calls = run("eks-updown.sh", fx, args=["down"])
check("updown down: a same-named cluster owned by someone else is not deleted (no write at all)",
      code == 1 and not writes_of(calls) and "not ours" in out, out)
fx = {k: v for k, v in DOWN.items() if k.startswith("sts")}
fx.update({"eks__describe-cluster__text": {"__by__": {"--name": {}}},
           "ec2__describe-launch-templates__text": {"__by__": {"--launch-template-names": {}}},
           "iam__get-role": {"__by__": {"--role-name": {}}}})
code, out, calls = run("eks-updown.sh", fx, args=["down"])
check("updown down on an empty account: exit 0, no write (re-runnable)", code == 0 and not writes_of(calls), out)

# ---- chapter 12: CHAPTER=12 eks-updown.sh (EBS CSI role, ECR repositories, add-ons, 2 nodes)
UP12 = copy.deepcopy(UP)
UP12["ecr__describe-repositories"] = {"__by__": {"--repository-names": {}}}
UP12["eks__describe-addon"] = {"__by__": {"--addon-name": {}}}
code, out, calls = run("eks-updown.sh", UP12, env_extra={"CHAPTER": "12"}, args=["up"])
w = writes_of(calls)
ops_w = [" ".join(x[:2]) for x in w]
want = (["iam create-role", "iam attach-role-policy", "iam create-role"] + ["iam attach-role-policy"] * 3
        + ["iam create-role", "iam attach-role-policy"] + ["ecr create-repository"] * 4
        + ["ec2 create-launch-template", "eks create-cluster", "eks create-nodegroup", "eks create-addon", "eks create-addon"])
check("updown up CHAPTER=12: exit 0 and writes roles x3, ECR x4, launch template, cluster, node group, add-ons x2",
      code == 0 and ops_w == want, "\n".join(ops_w) + "\n" + out)
names = [x[x.index(o) + 1] for x in w for o in ("--role-name", "--launch-template-name", "--name", "--nodegroup-name",
                                                 "--repository-name") if o in x]
check(f"updown up CHAPTER=12: every created name starts with {C12} ({len(names)} names)",
      names and all(n.startswith(C12) for n in names), str(names))
j = {" ".join(x[:2]) + ":" + str(k): " ".join(x) for k, x in enumerate(w)}
ebs_role = next((" ".join(x) for x in w if x[1] == "create-role" and f"{C12}-ebs-csi-role" in x), "")
ebs_pol = [" ".join(x) for x in w if x[1] == "attach-role-policy" and f"{C12}-ebs-csi-role" in x]
check("updown up CHAPTER=12: EBS CSI role trusts pods.eks.amazonaws.com with sts:TagSession, only AmazonEBSCSIDriverPolicy",
      "pods.eks.amazonaws.com" in ebs_role and "sts:TagSession" in ebs_role
      and ebs_pol == [f"iam attach-role-policy --role-name {C12}-ebs-csi-role --policy-arn "
                      "arn:aws:iam::aws:policy/service-role/AmazonEBSCSIDriverPolicy"], ebs_role + "\n" + str(ebs_pol))
ng = next((" ".join(x) for x in w if x[1] == "create-nodegroup"), "")
check("updown up CHAPTER=12: node group 2 x t4g.medium arm64", "minSize=2,maxSize=2,desiredSize=2" in ng
      and "--instance-types t4g.medium" in ng and "AL2023_ARM_64_STANDARD" in ng, ng)
addons = [" ".join(x) for x in w if x[1] == "create-addon"]
check("updown up CHAPTER=12: pod identity agent, then the EBS CSI driver bound to its role through Pod Identity",
      len(addons) == 2 and "--addon-name eks-pod-identity-agent" in addons[0]
      and "--addon-name aws-ebs-csi-driver" in addons[1]
      and f"serviceAccount=ebs-csi-controller-sa,roleArn=arn:aws:iam::{ACCT}:role/{C12}-ebs-csi-role" in addons[1]
      and all("Owner=t01" in x for x in addons), "\n".join(addons))
repos = [" ".join(x) for x in w if x[1] == "create-repository"]
check("updown up CHAPTER=12: ECR repositories tagged, scan off, no other options",
      len(repos) == 4 and all("Value=t01" in r and "scanOnPush=false" in r for r in repos), "\n".join(repos))
fx = copy.deepcopy(UP12)
fx["ecr__describe-repositories"] = {"__by__": {"--repository-names": {f"{C12}-flowports": {"repositories": [{}]}}}}
fx["ecr__describe-repositories__text"] = {"__by__": {"--repository-names": {
    f"{C12}-flowports": {"repositories[0].repositoryArn": "arn:aws:ecr:us-east-1:1:repository/x"}}}}
fx["ecr__list-tags-for-resource__text"] = {"tags[?Key=='Owner'].Value": "alice"}
code, out, calls = run("eks-updown.sh", fx, env_extra={"CHAPTER": "12"}, args=["up"])
check("updown up CHAPTER=12: a same-named ECR repository owned by someone else stops it before the cluster",
      code == 1 and "not ours" in out and not any(x[1] in ("create-cluster", "create-repository") for x in writes_of(calls)),
      out)
code, out, calls = run("eks-updown.sh", UP, env_extra={"CHAPTER": "13"}, args=["up"])
check("updown: CHAPTER=13 is refused (chapters 13-15 reuse the chapter-12 cluster), no AWS call",
      code == 2 and not calls, out)

REPO_TXT = {"__by__": {"--repository-names": {f"{C12}-{r}": {"repositories[0].repositoryArn": f"arn:aws:ecr:x:1:repository/{r}"}
                                              for r in ("flowports", "nfs", "probe", "app-java")}}}
DOWN12 = {
    "sts__get-caller-identity__text": BASE["sts__get-caller-identity__text"],
    "eks__describe-cluster__text": {"__by__": {"--name": {C12: {"cluster.tags.Owner": "t01"}}}},
    "eks__describe-nodegroup": {"__by__": {"--nodegroup-name": {f"{C12}-ng1": {"nodegroup": {}}}}},
    "ec2__describe-launch-templates__text": {"__by__": {"--launch-template-names": {
        f"{C12}-lt": {"LaunchTemplates[0].Tags[?Key=='Owner'].Value": "t01"}}}},
    "iam__get-role": {"__by__": {"--role-name": {f"{C12}-cluster-role": {}, f"{C12}-node-role": {}, f"{C12}-ebs-csi-role": {}}}},
    "iam__list-role-tags__text": {"Tags[?Key=='Owner'].Value": "t01"},
    "iam__list-attached-role-policies__text": {"AttachedPolicies[].PolicyArn": "arn:aws:iam::aws:policy/X"},
    "iam__list-instance-profiles-for-role__text": {"InstanceProfiles[].InstanceProfileName": ""},
    "ec2__describe-volumes__text": {"Volumes[].VolumeId": "vol-left1"},
    "ecr__describe-repositories": {"__by__": {"--repository-names": {f"{C12}-{r}": {"repositories": [{}]}
                                                                     for r in ("flowports", "nfs", "probe", "app-java")}}},
    "ecr__describe-repositories__text": REPO_TXT,
    "ecr__list-tags-for-resource__text": {"tags[?Key=='Owner'].Value": "t01"},
    # chapter 14 down, called first: nothing of chapter 14 exists
    "ec2__describe-flow-logs__text": {"FlowLogs[?Tags[?Key=='Owner'&&Value=='t01']].FlowLogId": "", "FlowLogs[].FlowLogId": ""},
    "logs__describe-log-groups__text": {"logGroups[?logGroupName=='tw-mile-t01-c14-flowlogs'].logGroupName": ""},
}
code, out, calls = run("eks-updown.sh", DOWN12, env_extra={"CHAPTER": "12"}, args=["down"])
w = writes_of(calls)
ops_w = [" ".join(x[:2]) for x in w]
want = (["eks delete-nodegroup", "eks delete-cluster", "ec2 delete-volume"] + ["ecr delete-repository"] * 4
        + ["ec2 delete-launch-template"] + ["iam detach-role-policy", "iam delete-role"] * 3)
check("updown down CHAPTER=12: node group, cluster, leftover volume, ECR x4, launch template, roles x3",
      code == 0 and ops_w == want, "\n".join(ops_w) + "\n" + out)
dv = [c for c in calls if "describe-volumes" in c]
check("updown down CHAPTER=12: leftover volumes are chosen by Owner, Purpose AND tw-poc=mile-week3 (never a week-4 volume), available only",
      dv and all(f"Name=tag:Owner,Values=t01" in c and "Name=tag:Purpose,Values=truewatch-lab-middle-mile" in c
                 and "Name=tag:tw-poc,Values=mile-week3" in c
                 and "Name=status,Values=available" in c for c in dv), "\n".join(dv))
check("updown down CHAPTER=12: ECR repositories deleted with --force (images included), only course names",
      all("--force" in " ".join(x) and x[x.index("--repository-name") + 1].startswith(C12) for x in w
          if x[1] == "delete-repository"), "\n".join(" ".join(x) for x in w))
fx = copy.deepcopy(DOWN12)
fx["ecr__list-tags-for-resource__text"] = {"tags[?Key=='Owner'].Value": "alice"}
code, out, calls = run("eks-updown.sh", fx, env_extra={"CHAPTER": "12"}, args=["down"])
check("updown down CHAPTER=12: a same-named ECR repository owned by someone else is not deleted, nothing after it",
      code == 1 and "not ours" in out and not any(x[1] in ("delete-repository", "delete-role", "delete-launch-template")
                                                for x in writes_of(calls)), out)

# ---- chapter 14: c14-flowlogs.sh up / down
LG = "tw-mile-t01-c14-flowlogs"
FR = "tw-mile-t01-c14-flowlogs-role"
UP14 = {
    "sts__get-caller-identity__text": BASE["sts__get-caller-identity__text"],
    "logs__describe-log-groups__text": {f"logGroups[?logGroupName=='{LG}'].logGroupName": ""},
    "iam__get-role": {"__by__": {"--role-name": {}}},
    "ec2__describe-instances__text": {"Reservations[].Instances[].InstanceId": "i-n1\ti-n2"},
    "ec2__describe-network-interfaces__text": {"NetworkInterfaces[].NetworkInterfaceId": "eni-1\teni-2\teni-3"},
    "ec2__describe-flow-logs__text": {"FlowLogs[].ResourceId": "eni-1"},
    "ec2__create-flow-logs__text": {"Unsuccessful[].Error.Message": ""},
}
code, out, calls = run("c14-flowlogs.sh", UP14, args=["up"])
w = writes_of(calls)
ops_w = [" ".join(x[:2]) for x in w]
check("c14 up: log group, retention, role, inline policy, flow logs for the 2 interfaces without one",
      code == 0 and ops_w == ["logs create-log-group", "logs put-retention-policy", "iam create-role", "iam put-role-policy",
                              "ec2 create-flow-logs"], "\n".join(ops_w) + "\n" + out)
cf = next((x for x in w if x[1] == "create-flow-logs"), [])
ids = cf[cf.index("--resource-ids") + 1:cf.index("--traffic-type")] if cf else []
check("c14 up: flow logs only on the node interfaces (eni-2 eni-3), NetworkInterface type, tagged, into our log group",
      ids == ["eni-2", "eni-3"] and "NetworkInterface" in cf and LG in cf and "Value=t01" in " ".join(cf)
      and f"role/{FR}" in " ".join(cf), " ".join(cf))
di = [c for c in calls if "describe-instances" in c]
check("c14 up: node instances found by the cluster tag of tw-mile-t01-c12",
      di and all("Name=tag:eks:cluster-name,Values=tw-mile-t01-c12" in c for c in di), "\n".join(di))
pol = next((" ".join(x) for x in w if x[1] == "put-role-policy"), "")
cr = next((" ".join(x) for x in w if x[1] == "create-role"), "")
check("c14 up: role trusted by vpc-flow-logs only (own account), inline policy writes only to our log group",
      "vpc-flow-logs.amazonaws.com" in cr and f'"aws:SourceAccount":"{ACCT}"' in cr
      and f"log-group:{LG}" in pol and pol.count('"Resource":"*"') == 1 and '"logs:DescribeLogGroups","Resource":"*"' in pol,
      cr + "\n" + pol)
fx = copy.deepcopy(UP14)
fx["ec2__describe-instances__text"] = {"Reservations[].Instances[].InstanceId": ""}
code, out, calls = run("c14-flowlogs.sh", fx, args=["up"])
check("c14 up without running nodes: stops before any flow log", code == 1 and "no running node" in out
      and not any(x[1] == "create-flow-logs" for x in writes_of(calls)), out)
DOWN14 = {
    "ec2__describe-flow-logs__text": {"FlowLogs[?Tags[?Key=='Owner'&&Value=='t01']].FlowLogId": "fl-1",
                                      "FlowLogs[].FlowLogId": "fl-1\tfl-2"},
    "ec2__delete-flow-logs__text": {"Unsuccessful[].Error.Message": ""},
    "logs__describe-log-groups__text": {f"logGroups[?logGroupName=='{LG}'].logGroupName": LG},
    "iam__get-role": {"__by__": {"--role-name": {FR: {}}}},
    "iam__list-role-tags__text": {"Tags[?Key=='Owner'].Value": "t01"},
    "iam__list-role-policies__text": {"PolicyNames[]": "write-own-log-group"},
}
code, out, calls = run("c14-flowlogs.sh", DOWN14, args=["down"])
w = writes_of(calls)
ops_w = [" ".join(x[:2]) for x in w]
check("c14 down: flow logs (by tag and by log group, once each), log group, inline policy, role",
      code == 0 and ops_w == ["ec2 delete-flow-logs", "logs delete-log-group", "iam delete-role-policy", "iam delete-role"]
      and w[0][w[0].index("--flow-log-ids") + 1:w[0].index("--flow-log-ids") + 3] == ["fl-1", "fl-2"],
      "\n".join(" ".join(x) for x in w) + "\n" + out)
df = [c for c in calls if "describe-flow-logs" in c and "tag:Owner" in c]
check("c14 down: flow logs are chosen by Owner, Purpose AND tw-poc=mile-week3 (never those of chapter 19)",
      df and all("Name=tag:Purpose,Values=truewatch-lab-middle-mile" in c and "Name=tag:tw-poc,Values=mile-week3" in c for c in df), str(df))
fx = copy.deepcopy(DOWN14)
fx["iam__list-role-tags__text"] = {"Tags[?Key=='Owner'].Value": "alice"}
code, out, calls = run("c14-flowlogs.sh", fx, args=["down"])
check("c14 down: a same-named role owned by someone else is not deleted",
      code == 1 and "not ours" in out and not any(x[1] in ("delete-role", "delete-role-policy") for x in writes_of(calls)), out)

code, out, calls = run("c14-flowlogs.sh", {"logs__describe-log-streams__text": {"length(logStreams)": "0"}},
                       env_extra={"FLOW_WAIT_TRIES": "2", "FLOW_WAIT_SLEEP": "0"}, args=["join", "c3"])
check("c14 join before AWS records anything: waits, then stops without a probe",
      code == 1 and "no flow record" in out and out.count("has not recorded") == 2 and "probe" not in out, out)


# ---- pure helpers: flowlog join, latency, the EKS job transform, the EKS overlay render
def py(script, args, stdin=""):
    r = subprocess.run([sys.executable, "-I", os.path.join(REPO, script), *args], input=stdin, capture_output=True,
                       text=True, timeout=60)
    return r.returncode, r.stdout + r.stderr


d = tempfile.mkdtemp(prefix="aws-selftest-py-")
try:
    dump = os.path.join(d, "dump.txt")
    with open(dump, "w") as f:
        for off, (tid, ip, port) in enumerate([("5eedc1aa", "10.0.1.5", "40001"), ("5eedc1bb", "10.0.1.5", "40002"),
                                               ("deadbeef", "10.0.1.9", "40009")]):
            f.write(f"{'LogAppendTime' if off % 2 else 'CreateTime'}:1\tOffset:{off}\t" + json.dumps({"measurement": "netflowscout", "tags": {
                "nfs_event": "http_request", "trace_id": tid, "client_ip": ip, "client_port": port}}) + "\n")
    ev = os.path.join(d, "ev.json")
    rec = lambda s, sp, dp="8080", proto="6": {"message": f"2 {ACCT} eni-2 {s} 10.0.2.7 {sp} {dp} {proto} 5 600 1 61 ACCEPT OK"}
    json.dump({"events": [rec("10.0.1.5", "40001"), rec("10.0.1.5", "40002")]}, open(ev, "w"))
    code, out = py("scripts/aws/flowlog-join.py", [dump, ev, "--trace-prefix", "5eedc1"])
    check("flowlog-join: both probe requests found by client IP + port, account id not printed",
          code == 0 and "2/2 probe requests found" in out and ACCT not in out, out)
    json.dump({"events": [rec("10.0.1.5", "40001"), rec("10.0.1.5", "40002", dp="9092"), rec("10.0.1.5", "40002", proto="17")]},
              open(ev, "w"))
    code, out = py("scripts/aws/flowlog-join.py", [dump, ev, "--trace-prefix", "5eedc1"])
    check("flowlog-join: a record to another port or over UDP does not count (1/2, exit 1)",
          code == 1 and "1/2 probe requests found" in out, out)
    code, out = py("scripts/aws/flowlog-join.py", [dump, ev, "--trace-prefix", "5eedff"])
    check("flowlog-join: no probe request of that marker is a failure, not a pass", code == 1 and "0/0" in out, out)
    # chapter 6 leaves plain text (its load ramp, the console producer) in the topic that chapters 8 and 9 join on
    tid, st = "5eedc1" + "0" * 25 + "1", {"client_address": "10.0.1.5", "network_peer_port": "40001", "http_route": "/health"}
    good = [{"category": "tracing", "timestamp": 1, "tags": {"span_kind": "server", "trace_id": tid, "span_id": "s1", **st}},
            {"measurement": "netflowscout", "tags": {"nfs_event": "http_request", "trace_id": tid, "client_ip": "10.0.1.5", "client_port": "40001"}},
            {"measurement": "socket", "timestamp": 1, "tags": {"signal": "device", "cef_probe_run": "lab-c1-0001", "client_ip": "10.0.1.5", "http_path": "/health"}}]
    with open(dump, "w") as f:
        for off, v in enumerate(["SSXVNJHPDQDXVCRASTVYBCWVMGNYKRXV", "12345", *map(json.dumps, good)]):
            f.write(f"CreateTime:1\tOffset:{off}\t{v}\n")
    code, out = py("scripts/join-kafka.py", [dump, "--trace-prefix", "5eedc1", "--cef-run", "lab-c1"])
    check("join-kafka: plain text of chapter 6 in the topic is counted and left out, the join still finds its request",
          code == 0 and "2 records of the topic are not lab records" in out and "1/1 requests" in out and "device  offset 4" in out, out)
    json.dump({"events": [rec("10.0.1.5", "40001")]}, open(ev, "w"))
    code, out = py("scripts/aws/flowlog-join.py", [dump, ev, "--trace-prefix", "5eedc1"])
    check("flowlog-join: plain text in the topic does not stop it", code == 0 and "1/1 probe requests found" in out, out)
finally:
    shutil.rmtree(d)
lines = ('LogAppendTime:1700000000150\t{"timestamp":1700000000000000000,"tags":{"cef_probe_run":"ramp-s1-x-000001"}}\n'
         'LogAppendTime:1700000000400\t{"timestamp":1700000000100000000,"tags":{"cef_probe_run":"ramp-s1-x-000002"}}\n'
         'LogAppendTime:9\t{"timestamp":0,"tags":{"cef_probe_run":"ramp-s2-x-000001"}}\n')
code, out = py("scripts/mm/latency.py", ["ramp-s1-x-"], lines)
check("latency: LogAppendTime - rt per record of the step only (150 and 300 ms)", code == 0 and out.strip() ==
      "p50 150 ms p95 300 ms max 300 ms n 2", out)
code, out = py("scripts/mm/latency.py", ["ramp-s1-x-"], lines.replace("LogAppendTime", "CreateTime"))
check("latency: CreateTime (a copy of rt, real run 2026-12-04: always 0 ms) is refused", code == 1 and "p50" not in out, out)
code, out = py("scripts/mm/latency.py", ["ramp-s9-"], lines)
check("latency: no record of the step is a failure", code == 1, out)
job = open(os.path.join(REPO, "k8s/jobs/probe.yaml")).read().replace("@TRAINEE@", "t01").replace("@MARKER@", "c1")
code, out = py("scripts/aws/eks-job.py", ["reg.example", "t01"], job)
check("eks-job: probe image from ECR, IfNotPresent, arm64, anti-affinity to the app pod",
      code == 0 and "image: reg.example/tw-mile-t01-c12-probe:local" in out and "imagePullPolicy: IfNotPresent" in out
      and "kubernetes.io/arch: arm64" in out and "app.kubernetes.io/name: app" in out and "Never\n" not in out.replace(
          "restartPolicy: Never\n", ""), out)
code, out = py("scripts/aws/eks-job.py", ["reg.example", "t01"], job.replace("imagePullPolicy: Never", ""))
check("eks-job: a template without the expected lines is refused, not half converted", code == 1, out)

kubectl = os.path.join(REPO, ".tools/bin/kubectl")
if os.access(kubectl, os.X_OK):
    t = "zzselftest"
    rd = os.path.join(REPO, ".tools/run", f"aws-{t}")
    os.makedirs(rd, exist_ok=True)
    try:
        open(os.path.join(rd, "registry"), "w").write("111122223333.dkr.ecr.us-east-1.amazonaws.com\n")
        r = subprocess.run(["bash", "-c", "source scripts/mm/lib.sh; render"], cwd=REPO, capture_output=True, text=True,
                           env={**os.environ, "TRAINEE": t, "MM_TARGET": "eks"}, timeout=60)
        y = r.stdout
        imgs = [l.split("image:")[1].strip() for l in y.splitlines() if "image:" in l]
        lab = [i for i in imgs if "tw-mile" in i]
        check("eks overlay render: 3 lab images from the trainee's ECR, no placeholder, no t01 left",
              r.returncode == 0 and len(lab) == 3 and all(i.startswith(f"111122223333.dkr.ecr.us-east-1.amazonaws.com/tw-mile-{t}-c12-")
                                                          for i in lab) and "registry.invalid" not in y and "t01" not in y, y[-3000:] + r.stderr)
        n_tpl = y.count("\n  template:\n")
        check(f"eks overlay render: every pod template asks for arm64 ({y.count('kubernetes.io/arch: arm64')} of {n_tpl})",
              n_tpl >= 5 and y.count("kubernetes.io/arch: arm64") == n_tpl, y[-2000:])
        check("eks overlay render: Kafka claim on StorageClass mm-<trainee>-gp3, volume tags Owner/Purpose/tw-poc/Name",
              f"storageClassName: mm-{t}-gp3" in y and f"tagSpecification_1: Owner={t}" in y
              and f"tagSpecification_4: Name=tw-mile-{t}-c12-kafka" in y and "provisioner: ebs.csi.aws.com" in y
              and "imagePullPolicy: Never" not in y, y[:1500])
        os.remove(os.path.join(rd, "registry"))
        r = subprocess.run(["bash", "-c", "source scripts/mm/lib.sh; render"], cwd=REPO, capture_output=True, text=True,
                           env={**os.environ, "TRAINEE": t, "MM_TARGET": "eks"}, timeout=60)
        check("eks overlay render without a registry file: refused", r.returncode != 0 and "no registry" in r.stdout + r.stderr,
              r.stdout + r.stderr)
        code, out = py("scripts/aws/test/stack_check.py", [])
        check("eks overlay: all pods fit on one t4g.medium by memory request; topic uses LogAppendTime; app is replaced", code == 0, out)
        with open(os.path.join(rd, "old.yaml"), "w") as f:  # the state of 2026-12-04: limits only, default topic
            f.write(re.sub(r"^ +requests:\n +memory: .*\n", "", y, flags=re.M)
                    .replace("message.timestamp.type=LogAppendTime", "x=y").replace("type: Recreate", "type: RollingUpdate"))
        code, out = py("scripts/aws/test/stack_check.py", [os.path.join(rd, "old.yaml")])
        check("eks overlay: stack_check fails on limits only, the default topic and a rolling app", code == 1 and out.count("FAIL ") == 4, out)
    finally:
        shutil.rmtree(rd, ignore_errors=True)
else:
    print("SKIP eks overlay render: .tools/bin/kubectl missing (scripts/mm/fetch-kubectl.sh); 6 checks not run")

ops = sorted({" ".join(c.split()[:2]) for c in all_calls})
writes = [o for o in ops if o != "--version" and not o.split()[-1].startswith(("describe-", "list-", "get-", "head-"))]
check(f"read-only: {len(all_calls)} calls, {len(ops)} distinct operations, none is a write", not writes and ops,
      f"non-read ops: {writes}")
print("INFO operations used: " + ", ".join(ops))
bad = results.count(False)
print(f"RESULT {'PASS' if not bad else 'FAIL'} aws selftest ({len(results)} checks, {bad} failing)")
sys.exit(1 if bad else 0)
