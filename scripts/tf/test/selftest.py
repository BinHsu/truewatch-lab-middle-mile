#!/usr/bin/env python3
"""Offline self-test of week 4 (terraform/ch16-ch19, scripts/tf/tf.sh). No AWS account, no TrueWatch token, no AWS call.
Run: python3 scripts/tf/test/selftest.py      (first run downloads the pinned providers into .tools/tf-plugin-cache)

1. terraform fmt -check; per chapter: init -backend=false (lock file read-only), validate, and `terraform test` with a
   MOCKED provider (tests/plan.tftest.hcl: names, tags, node shape, flow-log targets, refusals). AWS and TrueWatch
   credentials are removed from the environment, so a test that tried to reach a real API would fail, not pass.
2. Static: every chapter's aws provider has default_tags Owner/Purpose/tw-poc=mile-week4; every taggable resource of
   the module sets tags = local.tags (default_tags do not reach what EKS launches from the launch template).
3. Mutations: the chapter tests must FAIL when the module's tw-poc tag or the cluster prefix is changed.
4. verify-empty (scripts/aws/verify-empty.sh, unchanged) on the shapes Terraform leaves: each planted week-4 leftover
   must FAIL, other people's c17 cluster must not.
5. tf.sh destroy order with a fake terraform and the fake aws: chapter 17 refuses while 19 has state, never waits for the
   TrueWatch key of 18 and never stops because the cluster is half gone; after
   destroy it sweeps only available volumes tagged Owner + Purpose + tw-poc=mile-week4.
6. eks-job.py and the EKS overlay with EKS_CH=17 (week 4) and unset (week 3, unchanged); then the week-3 self-test.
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
TFDIR = os.path.join(REPO, "terraform")
CACHE = os.path.join(REPO, ".tools/tf-plugin-cache")
CHAPTERS = ["ch16", "ch17", "ch18", "ch19"]
TF = shutil.which("terraform")
results = []


def check(name, ok, detail=""):
    results.append(ok)
    print(("PASS " if ok else "FAIL ") + name + ("" if ok else f"\n{detail[-3000:]}"))


def offline_env(data_dir):
    env = {k: v for k, v in os.environ.items()
           if not k.startswith(("AWS_", "TRUEWATCH_", "TF_VAR_")) and k not in ("TF_DATA_DIR", "TF_CLI_ARGS")}
    env.update({"AWS_CONFIG_FILE": "/nonexistent", "AWS_SHARED_CREDENTIALS_FILE": "/nonexistent",
                "AWS_EC2_METADATA_DISABLED": "true", "TF_PLUGIN_CACHE_DIR": CACHE, "TF_DATA_DIR": data_dir,
                "TF_IN_AUTOMATION": "1", "CHECKPOINT_DISABLE": "1"})
    return env


def tf(args, cwd, data_dir, timeout=600):
    r = subprocess.run([TF, *args, "-no-color"], cwd=cwd, env=offline_env(data_dir), capture_output=True, text=True,
                       timeout=timeout)
    return r.returncode, r.stdout + r.stderr


def tf_chapter(root, data_root, label):
    """init + validate + test of one chapter directory; returns the test output."""
    d = os.path.join(data_root, os.path.basename(root))
    code, out = tf(["init", "-backend=false", "-input=false", "-lockfile=readonly"], root, d)
    check(f"{label}: terraform init (pinned by .terraform.lock.hcl)", code == 0, out)
    code, out = tf(["validate"], root, d)
    check(f"{label}: terraform validate", code == 0 and "The configuration is valid" in out, out)
    code, out = tf(["test"], root, d)
    return code, out


# ---- 1. fmt, init, validate, test per chapter
if not TF:
    check("terraform on PATH", False, "terraform not found")
else:
    os.makedirs(CACHE, exist_ok=True)
    code, out = tf(["fmt", "-check", "-recursive", TFDIR], REPO, os.path.join(REPO, ".tools/tf/selftest"))
    check("terraform fmt -check -recursive terraform/", code == 0, out)
    data_root = os.path.join(REPO, ".tools/tf/selftest")
    for ch in CHAPTERS:
        root = os.path.join(TFDIR, ch)
        code, out = tf_chapter(root, data_root, ch)
        m = re.search(r"Success! (\d+) passed, 0 failed", out)
        check(f"{ch}: terraform test with the mocked provider ({m.group(1) if m else 0} runs passed)",
              code == 0 and m and int(m.group(1)) >= 2, out)

# ---- 2. static tag checks
UNTAGGABLE = {"aws_iam_role_policy_attachment", "aws_iam_role_policy"}
for ch in ("ch16", "ch17", "ch19"):
    src = open(os.path.join(TFDIR, ch, "providers.tf")).read()
    dt = re.search(r"default_tags\s*{\s*tags\s*=\s*{([^}]*)}", src)
    body = dt.group(1) if dt else ""
    check(f"{ch}: provider default_tags Owner = var.trainee, Purpose, tw-poc = mile-week4",
          bool(dt) and re.search(r"Owner\s*=\s*var\.trainee", body) and '"truewatch-lab-middle-mile"' in body
          and re.search(r'"tw-poc"\s*=\s*"mile-week4"', body) is not None, src)
mod = "".join(open(os.path.join(TFDIR, "modules/eks-lab", f)).read() for f in ("main.tf",))
blocks = re.findall(r'^resource "(aws_[a-z0-9_]+)" "([a-z0-9_]+)" {(.*?)^}', mod, re.S | re.M)
missing = [f"{t}.{n}" for t, n, b in blocks if t not in UNTAGGABLE and not re.search(r"^\s*tags\s*=\s*local\.tags", b, re.M)]
check(f"module eks-lab: every taggable resource sets tags = local.tags ({len(blocks)} resources)",
      blocks and not missing, f"missing: {missing}")
lt = next((b for t, n, b in blocks if t == "aws_launch_template"), "")
check("module eks-lab: launch template copies the tags and a Name with our prefix onto instance, volume and network interface",
      '["instance", "volume", "network-interface"]' in lt and "tags          = merge(local.tags, { Name = \"${local.cluster}-node\" })" in lt, lt)
names = [n for t, _, b in blocks for n in re.findall(r'^  (?:name|node_group_name)\s*=\s*"([^"]+)"', b, re.M)]
check(f"module eks-lab: every literal name is built from local.cluster ({len(names)} names)",
      names and all(n.startswith("${local.cluster}") for n in names), str(names))

ch18 = open(os.path.join(TFDIR, "ch18/main.tf")).read()
tg = re.search(r'^  tags\s*=\s*\[(.*)\]', ch18, re.M)
check("ch18: the monitor does not take the tag \"terraform\" (chapter 5 puts it on a dashboard: 400 ft.TagScopeMismatch)",
      tg is not None and '"terraform"' not in tg.group(1), str(tg and tg.group(0)))

# ---- 3. mutations: the chapter tests detect a changed tag and a changed prefix
if TF:
    for label, f, old, new, ch in [
        ("tw-poc default changed to mile-week3", "modules/eks-lab/variables.tf", 'default     = "mile-week4"',
         'default     = "mile-week3"', "ch16"),
        ("prefix changed to tw-lab-", "modules/eks-lab/main.tf", 'prefix  = "tw-mile-${var.trainee}-"',
         'prefix  = "tw-lab-${var.trainee}-"', "ch17"),
        ("flow log on the VPC instead of interfaces", "ch19/main.tf", "eni_id                   = each.key",
         "vpc_id                   = each.key", "ch19"),
    ]:
        tmp = tempfile.mkdtemp(prefix="tf-mut-")
        try:
            dst = os.path.join(tmp, "terraform")
            shutil.copytree(TFDIR, dst, ignore=shutil.ignore_patterns(".terraform"))
            p = os.path.join(dst, f)
            s = open(p).read()
            if old not in s:
                check(f"mutation {label}: target text present", False, f"'{old}' not in {f}")
                continue
            open(p, "w").write(s.replace(old, new, 1))
            code, out = tf_chapter(os.path.join(dst, ch), os.path.join(tmp, "data"), f"mutation {label} ({ch})")
            check(f"mutation {label}: {ch} terraform test FAILS", code != 0 and "failed" in out, out)
        finally:
            shutil.rmtree(tmp)

# ---- 4. verify-empty on what Terraform leaves behind (fake aws from the week-3 self-test)
ACCT = "111122223333"
FAKE = os.path.join(REPO, "scripts/aws/test/fake-aws")


def run(cmd, fx, env_extra=None, extra_bin=None):
    d = tempfile.mkdtemp(prefix="tf-selftest-")
    try:
        bindir = os.path.join(d, "bin")
        os.mkdir(bindir)
        shutil.copy(FAKE, os.path.join(bindir, "aws"))
        os.chmod(os.path.join(bindir, "aws"), 0o755)
        for name, body in (extra_bin or {}).items():
            open(os.path.join(bindir, name), "w").write(body)
            os.chmod(os.path.join(bindir, name), 0o755)
        fxdir = os.path.join(d, "fx")
        os.mkdir(fxdir)
        for k, v in fx.items():
            json.dump(v, open(os.path.join(fxdir, k + ".json"), "w"))
        log = os.path.join(d, "calls.log")
        open(log, "w").close()
        env = {"PATH": bindir + ":/usr/bin:/bin", "HOME": d, "TRAINEE": "t01", "AWS_REGION": "us-east-1",
               "FAKE_AWS_DIR": fxdir, "FAKE_AWS_LOG": log, "FAKE_TF_LOG": os.path.join(d, "tf.log"), "LANG": "C"}
        env.update(env_extra or {})
        try:
            r = subprocess.run(["bash", *cmd], env=env, capture_output=True, text=True, timeout=60, cwd=REPO, stdin=subprocess.DEVNULL)
        except subprocess.TimeoutExpired:
            r = subprocess.CompletedProcess(cmd, 124, "", "no end after 60 s")
        calls = open(log).read().splitlines()
        tfcalls = open(env["FAKE_TF_LOG"]).read().splitlines() if os.path.exists(env["FAKE_TF_LOG"]) else []
        return r.returncode, r.stdout + r.stderr, calls, tfcalls
    finally:
        shutil.rmtree(d)


def tags(d=None, **kv):
    return [{"Key": k, "Value": v} for k, v in {**(d or {}), **kv}.items()]


W4 = tags({"tw-poc": "mile-week4"}, Owner="t01", Purpose="truewatch-lab-middle-mile")
C17 = "tw-mile-t01-c17"
BASE = {"sts__get-caller-identity__text": {"Account": ACCT},
        "eks__list-clusters": {"clusters": ["tw-mile-t02-c17"]},
        "eks__describe-cluster": {"__by__": {"--name": {}}},
        "eks__list-nodegroups": {"__by__": {"--cluster-name": {}}},
        "ecr__describe-repositories": {"__default__": {"repositories": [{"repositoryName": "tw-mile-t02-c17-nfs"}]},
                                       "__by__": {"--repository-names": {}}},
        "logs__describe-log-groups": {"logGroups": [{"logGroupName": "tw-mile-t02-c19-flowlogs"}]}}
VE = [os.path.join(REPO, "scripts/aws/verify-empty.sh")]
code, out, calls, _ = run(VE, BASE, {"TW_POC": "mile-week4"})
check("verify-empty, account with only another trainee's week-4 objects: RESULT PASS, nothing of t02 printed",
      code == 0 and "RESULT PASS" in out and "t02" not in out, out)


def plant_cluster(fx):
    fx["eks__list-clusters"]["clusters"].append(C17)
    fx["eks__describe-cluster"]["__by__"]["--name"][C17] = {"cluster": {"name": C17, "status": "DELETING"}}
    fx["eks__list-nodegroups"]["__by__"]["--cluster-name"][C17] = {"nodegroups": []}


PLANTS = [
    ("EKS cluster c17 still DELETING after terraform destroy timed out", plant_cluster, f"FAIL EKS clusters left: {C17}"),
    ("ECR repository c17 (force_delete off by hand)", lambda fx: fx["ecr__describe-repositories"]["__default__"][
        "repositories"].append({"repositoryName": f"{C17}-probe"}), f"FAIL ECR repositories left: {C17}-probe"),
    ("Kafka volume made by the CSI driver, tags Owner + tw-poc=mile-week4 only", lambda fx: fx.__setitem__(
        "ec2__describe-volumes", {"Volumes": [{"VolumeId": "vol-k", "State": "available",
                                              "Tags": tags({"tw-poc": "mile-week4"}, Owner="t01")}]}),
     "FAIL EBS volumes left: vol-k"),
    ("flow log with default_tags", lambda fx: fx.__setitem__("ec2__describe-flow-logs", {"FlowLogs": [
        {"FlowLogId": "fl-w4a", "LogGroupName": "", "Tags": W4}]}), "FAIL VPC flow logs left: fl-w4a"),
    ("flow log untagged, LogDestination = our c19 log group ARN", lambda fx: fx.__setitem__(
        "ec2__describe-flow-logs", {"FlowLogs": [{"FlowLogId": "fl-w4b", "Tags": [],
                                                  "LogDestination": f"arn:aws:logs:us-east-1:{ACCT}:log-group:tw-mile-t01-c19-flowlogs"}]}),
     "FAIL VPC flow logs left: fl-w4b"),
    ("log group c19", lambda fx: fx["logs__describe-log-groups"]["logGroups"].append(
        {"logGroupName": "tw-mile-t01-c19-flowlogs"}), "FAIL CloudWatch log groups left: tw-mile-t01-c19-flowlogs"),
    ("IAM role c17 EBS CSI", lambda fx: fx.__setitem__("iam__list-roles", {"Roles": [{"RoleName": f"{C17}-ebs-csi-role"}]}),
     f"FAIL IAM roles left: {C17}-ebs-csi-role"),
    ("launch template c16", lambda fx: fx.__setitem__("ec2__describe-launch-templates", {"LaunchTemplates": [
        {"LaunchTemplateId": "lt-w4", "LaunchTemplateName": "tw-mile-t01-c16-lt", "Tags": W4}]}),
     "FAIL launch templates left: lt-w4"),
]
for name, mut, want in PLANTS:
    fx = copy.deepcopy(BASE)
    mut(fx)
    code, out, calls, _ = run(VE, fx, {"TW_POC": "mile-week4"})
    check(f"verify-empty, planted {name}: '{want}', RESULT FAIL", code == 1 and want in out and "RESULT FAIL" in out, out)

# ---- 5. tf.sh order and sweep, with a fake terraform (no AWS: the aws CLI is the fake too)
FAKE_TF = """#!/bin/sh
echo "$*" >> "$FAKE_TF_LOG"
case "$1" in
  version) echo '{"terraform_version":"1.15.8"}' ;;
  destroy) for f in $FAKE_TF_CLEAR; do echo '{"version":4,"resources":[]}' > "$f"; done ;;
esac
exit 0
"""
T = "zztftest"
sd = os.path.join(REPO, ".tools/run", f"tf-{T}")
STATE_FULL = {"version": 4, "resources": [{"mode": "managed", "type": "aws_flow_log", "name": "node",
                                           "instances": [{"index_key": "eni-1"}]}]}
STATE_EMPTY = {"version": 4, "resources": [{"mode": "data", "type": "aws_instances", "name": "nodes", "instances": [{}]}]}
TFSH = [os.path.join(REPO, "scripts/tf/tf.sh")]
try:
    os.makedirs(sd, exist_ok=True)
    json.dump(STATE_FULL, open(os.path.join(sd, "c19.tfstate"), "w"))
    json.dump(STATE_FULL, open(os.path.join(sd, "c17.tfstate"), "w"))
    fx = {"sts__get-caller-identity__text": {"Account": ACCT}}
    code, out, calls, tfc = run(TFSH + ["destroy", "17"], fx, {"TRAINEE": T}, {"terraform": FAKE_TF})
    check("tf.sh destroy 17 while chapter 19 has state: refused, terraform destroy never called",
          code == 1 and "destroy 19 first" in out and not any(c.startswith("destroy") for c in tfc), out + str(tfc))
    json.dump(STATE_EMPTY, open(os.path.join(sd, "c19.tfstate"), "w"))
    fx["ec2__describe-volumes__text"] = {"Volumes[].VolumeId": "vol-left1\tvol-left2"}
    code, out, calls, tfc = run(TFSH + ["destroy", "17"], fx,
                                {"TRAINEE": T, "FAKE_TF_CLEAR": os.path.join(sd, "c17.tfstate")}, {"terraform": FAKE_TF})
    writes = [c for c in calls if not c.split()[1].startswith(("describe-", "get-", "list-"))]
    dv = [c for c in calls if "describe-volumes" in c]
    check("tf.sh destroy 17 (19 and 18 empty, no kubeconfig): terraform destroy, then the two leftover volumes, state empty",
          code == 0 and any(c.startswith("destroy") for c in tfc)
          and [w.split()[:4] for w in writes] == [["ec2", "delete-volume", "--volume-id", "vol-left1"],
                                                 ["ec2", "delete-volume", "--volume-id", "vol-left2"]]
          and "state c17 is empty" in out, out + "\n" + "\n".join(calls) + "\n" + str(tfc))
    check("tf.sh destroy 17: volumes chosen by Owner AND Purpose AND tw-poc=mile-week4 AND available",
          dv and all(f"Name=tag:Owner,Values={T}" in c and "Name=tag:Purpose,Values=truewatch-lab-middle-mile" in c
                     and "Name=tag:tw-poc,Values=mile-week4" in c and "Name=status,Values=available" in c for c in dv), str(dv))
    check("tf.sh: terraform state under .tools/run/tf-<trainee>/ is git-ignored",
          subprocess.run(["git", "check-ignore", "-q", os.path.join(sd, "c17.tfstate")], cwd=REPO).returncode == 0)
    # A cluster costs money: neither a lost TrueWatch key nor a half-finished earlier destroy may block destroy 17.
    kd = os.path.join(REPO, ".tools/run", f"aws-{T}")
    kc = "apiVersion: v1\nkind: Config\nclusters: [{name: c, cluster: {server: 'https://127.0.0.1:9'}}]\ncontexts: [{name: c, context: {cluster: c, user: u}}]\nusers: [{name: u, user: {}}]\ncurrent-context: c\n"
    clear = {"TRAINEE": T, "FAKE_TF_CLEAR": os.path.join(sd, "c17.tfstate")}
    for label, c18, cluster, kcfg in (("chapter 18 has state and there is no API key", True, None, False),
                                      ("kubeconfig left, cluster already gone", False, {}, True),
                                      ("kubeconfig left, cluster there, no node answers", False, {f"tw-mile-{T}-c17": {}}, True)):
        json.dump(STATE_FULL, open(os.path.join(sd, "c17.tfstate"), "w"))
        json.dump(STATE_FULL if c18 else STATE_EMPTY, open(os.path.join(sd, "c18.tfstate"), "w"))
        if kcfg:
            os.makedirs(kd, exist_ok=True)
            open(os.path.join(kd, "kubeconfig"), "w").write(kc)
        f2 = {**fx, **({} if cluster is None else {"eks__describe-cluster": {"__by__": {"--name": cluster}}})}
        code, out, calls, tfc = run(TFSH + ["destroy", "17"], f2, {**clear, "TF_YES": "1", "KUBECTL_LIMIT": "5"}, {"terraform": FAKE_TF})
        check(f"tf.sh destroy 17, {label}: the cluster is destroyed, without a prompt",
              code == 0 and "destroy -input=false -auto-approve" in tfc and "state c17 is empty" in out
              and (not c18 or "WARN chapter 18" in out), out + str(tfc))
    json.dump(STATE_FULL, open(os.path.join(sd, "c17.tfstate"), "w"))
    code, out, calls, tfc = run(TFSH + ["apply", "19"], fx, {"TRAINEE": T, "TF_YES": "1"}, {"terraform": FAKE_TF})
    check("tf.sh apply 19 with TF_YES=1 and no saved plan: refused, terraform apply never called",
          code == 1 and "saved plan only" in out and not any(c.startswith("apply") for c in tfc), out + str(tfc))
    open(os.path.join(sd, "c19.tfplan"), "w").close()
    code, out, calls, tfc = run(TFSH + ["apply", "19"], fx, {"TRAINEE": T, "TF_YES": "1"}, {"terraform": FAKE_TF})
    check("tf.sh apply 19 with TF_YES=1: applies exactly the saved plan, once",
          code == 0 and f"apply -input=false {sd}/c19.tfplan" in tfc and not os.path.exists(os.path.join(sd, "c19.tfplan")), out + str(tfc))
    code, out, calls, tfc = run(TFSH + ["destroy", "17"], fx, clear, {"terraform": FAKE_TF})
    check("tf.sh without TF_YES=1: terraform asks for yes", "destroy -input=true" in tfc, str(tfc))
    code, out, calls, tfc = run(TFSH + ["init", "17"], fx, {"TRAINEE": T}, {"terraform": FAKE_TF})
    ini = next((c for c in tfc if c.startswith("init")), "")
    check("tf.sh init 17: lock file read-only, local state path .tools/run/tf-<trainee>/c17.tfstate",
          code == 0 and "-lockfile=readonly" in ini and f"-backend-config=path={sd}/c17.tfstate" in ini, out + ini)
    code, out, calls, tfc = run(TFSH + ["apply", "19"], fx, {"TRAINEE": T}, {"terraform": FAKE_TF})
    check("tf.sh apply 19 without chapter 17: refused before terraform apply",
          code == 1 and "needs the chapter-17 cluster" in out and not any(c.startswith("apply") for c in tfc), out)
    os.remove(os.path.join(sd, "c17.tfstate")) if os.path.exists(os.path.join(sd, "c17.tfstate")) else None
    code, out, calls, tfc = run(TFSH + ["apply", "16"], {**fx, "eks__update-kubeconfig": {}}, {"TRAINEE": T}, {"terraform": FAKE_TF})
    check("tf.sh apply 16: kubectl comes from .tools/bin, or its absence is reported before terraform apply",
          "command not found" not in out and (any(c.startswith("apply") for c in tfc)
                                              == os.access(os.path.join(REPO, ".tools/bin/kubectl"), os.X_OK)), out + str(tfc))
    code, out, calls, tfc = run(TFSH + ["join", "c4"], {**fx, "logs__describe-log-streams__text": {"length(logStreams)": "0"}},
                                {"TRAINEE": T, "FLOW_WAIT_TRIES": "2", "FLOW_WAIT_SLEEP": "0"}, {"terraform": FAKE_TF})
    check("tf.sh join before AWS records anything: waits, then stops without a probe",
          code == 1 and "no flow record" in out and out.count("has not recorded") == 2 and "probe" not in out, out)
    code, out, calls, tfc = run(TFSH + ["plan", "20"], fx, {"TRAINEE": T}, {"terraform": FAKE_TF})
    check("tf.sh: chapter 20 is not a Terraform root (exit 2, no terraform call)", code == 2 and not tfc, out)
finally:
    shutil.rmtree(sd, ignore_errors=True)
    shutil.rmtree(os.path.join(REPO, ".tools/run", f"aws-{T}"), ignore_errors=True)
    shutil.rmtree(os.path.join(REPO, ".tools/tf", T), ignore_errors=True)


# ---- 6. in-cluster pieces with EKS_CH=17, and week 3 unchanged
def py(script, args, stdin=""):
    r = subprocess.run([sys.executable, "-I", os.path.join(REPO, script), *args], input=stdin, capture_output=True,
                       text=True, timeout=60)
    return r.returncode, r.stdout + r.stderr


job = open(os.path.join(REPO, "k8s/jobs/probe.yaml")).read().replace("@TRAINEE@", "t01").replace("@MARKER@", "c1")
code, out = py("scripts/aws/eks-job.py", ["reg.example", "t01", "17"], job)
check("eks-job.py chapter 17: probe image from tw-mile-t01-c17-probe", code == 0 and "reg.example/tw-mile-t01-c17-probe:local" in out, out)
code, out = py("scripts/aws/eks-job.py", ["reg.example", "t01"], job)
check("eks-job.py without a chapter: still tw-mile-t01-c12-probe (week 3)", code == 0 and "tw-mile-t01-c12-probe:local" in out, out)
code, out = py("scripts/aws/eks-job.py", ["reg.example", "t01", "13"], job)
check("eks-job.py chapter 13: refused", code == 1, out)
kubectl = os.path.join(REPO, ".tools/bin/kubectl")
if os.access(kubectl, os.X_OK):
    t = "zztf"
    rd = os.path.join(REPO, ".tools/run", f"aws-{t}")
    os.makedirs(rd, exist_ok=True)
    try:
        open(os.path.join(rd, "registry"), "w").write("111122223333.dkr.ecr.us-east-1.amazonaws.com\n")
        for ch, poc in (("17", "mile-week4"), (None, "mile-week3")):
            env = {**os.environ, "TRAINEE": t, "MM_TARGET": "eks"}
            env.pop("EKS_CH", None)
            if ch:
                env["EKS_CH"] = ch
            r = subprocess.run(["bash", "-c", "source scripts/mm/lib.sh; render"], cwd=REPO, capture_output=True,
                               text=True, env=env, timeout=60)
            y = r.stdout
            c = ch or "12"
            lab = [l.split("image:")[1].strip() for l in y.splitlines() if "image:" in l and "tw-mile" in l]
            check(f"overlay render EKS_CH={ch or '(unset)'}: 3 images from tw-mile-{t}-c{c}-*, volume tags tw-poc={poc}, Name c{c}-kafka",
                  r.returncode == 0 and len(lab) == 3 and all(f"/tw-mile-{t}-c{c}-" in i for i in lab)
                  and f"tagSpecification_3: tw-poc={poc}" in y and f"tagSpecification_4: Name=tw-mile-{t}-c{c}-kafka" in y,
                  y[-2500:] + r.stderr)
        r = subprocess.run(["bash", "-c", "source scripts/mm/lib.sh; echo $CTX"], cwd=REPO, capture_output=True, text=True,
                           env={**os.environ, "TRAINEE": t, "MM_TARGET": "eks", "EKS_CH": "15"}, timeout=60)
        check("scripts/mm/lib.sh EKS_CH=15: refused (exit 2)", r.returncode == 2, r.stdout + r.stderr)
    finally:
        shutil.rmtree(rd, ignore_errors=True)
else:
    print("SKIP overlay render: .tools/bin/kubectl missing (scripts/mm/fetch-kubectl.sh); 3 checks not run")

r = subprocess.run([sys.executable, os.path.join(REPO, "scripts/aws/test/selftest.py")], capture_output=True, text=True,
                   timeout=900)
last = (r.stdout.strip().splitlines() or [""])[-1]
check(f"week-3 self-test still passes ({last})", r.returncode == 0 and last.startswith("RESULT PASS"), r.stdout[-3000:] + r.stderr)

bad = results.count(False)
print(f"RESULT {'PASS' if not bad else 'FAIL'} tf selftest ({len(results)} checks, {bad} failing)")
sys.exit(1 if bad else 0)
