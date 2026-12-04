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
}
OTHER_IDS = ["prod-api", "tw-mile-t02", "tw-mile-t011", "i-other", "vol-other", "eni-other", "nat-other",
             "eipalloc-other", "vpc-other", "igw-other", "sg-other", "lt-other", "k8s-prod-web", "prod-logs",
             "AWSServiceRole", "prod-node", "eks-other1", "eks-prod-ng"]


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
check(f"base: one PASS line per resource type ({n_pass}, want 18)", n_pass == 18, out)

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

ops = sorted({" ".join(c.split()[:2]) for c in all_calls})
writes = [o for o in ops if o != "--version" and not o.split()[-1].startswith(("describe-", "list-", "get-", "head-"))]
check(f"read-only: {len(all_calls)} calls, {len(ops)} distinct operations, none is a write", not writes and ops,
      f"non-read ops: {writes}")
print("INFO operations used: " + ", ".join(ops))
bad = results.count(False)
print(f"RESULT {'PASS' if not bad else 'FAIL'} aws selftest ({len(results)} checks, {bad} failing)")
sys.exit(1 if bad else 0)
