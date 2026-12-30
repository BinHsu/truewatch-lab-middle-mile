#!/usr/bin/env python3
"""Offline: on a computer that is not arm64 every start script of chapters 6-20 says so in one line and starts nothing.
Run: python3 scripts/mm/test-arch.py    (a fake uname, and traps for curl, docker, colima, kubectl, aws and terraform)"""
import os
import pathlib
import subprocess
import sys
import tempfile

REPO = pathlib.Path(__file__).resolve().parents[2]
STARTS = [["scripts/fetch-vendor.sh"], ["scripts/mm/fetch-kubectl.sh"], ["scripts/mm/cluster-up.sh"], ["scripts/mm/chapter.sh", "6"],
          ["scripts/mm/up.sh"], ["scripts/aws/eks-stack.sh", "images"], ["scripts/aws/eks-updown.sh", "up"], ["scripts/tf/tf.sh", "apply", "17"]]
CLEANUP = ["scripts/mm/teardown.sh", "scripts/mm/verify-empty.sh", "scripts/aws/verify-empty.sh"]
bad = n = 0


def check(name, ok, out):
    global bad, n
    n += 1
    bad += not ok
    print(("PASS " if ok else "FAIL ") + name + ("" if ok else "\n" + out[-1500:]))


with tempfile.TemporaryDirectory() as d:
    def tool(name, body):
        p = pathlib.Path(d, name)
        p.write_text("#!/bin/sh\n" + body)
        p.chmod(0o755)
    trap = f'echo "{{0}} $*" >> {d}/started\nexit 1\n'
    for t in ("curl", "docker", "colima", "kubectl"):
        tool(t, trap.replace("{0}", t))
    # these two answer the questions a script asks before it starts anything
    tool("aws", f'case "$*" in --version) echo aws-cli/2.37.5 ;; *get-caller-identity*) echo 111122223333 ;; *) echo "aws $*" >> {d}/started; exit 1 ;; esac\n')
    tool("terraform", f'case "$1" in version) echo \'{{"terraform_version":"1.15.8"}}\' ;; *) echo "terraform $*" >> {d}/started; exit 1 ;; esac\n')
    tool("uname", 'echo "${FAKE_ARCH}"\n')
    env = {"PATH": f"{d}:{os.path.dirname(sys.executable)}:/usr/bin:/bin", "HOME": d, "TRAINEE": "zzarch", "CHAPTER": "12", "KUBECTL": f"{d}/kubectl"}
    for label, sysctl, want in (("an Intel or AMD computer", "exit 1\n", "arm64 computers only, this one is x86_64"),
                                ("Rosetta on an arm64 Mac", "echo 1\n", "Intel mode (Rosetta)")):
        tool("sysctl", sysctl)
        for cmd in STARTS:
            r = subprocess.run(["bash", str(REPO / cmd[0]), *cmd[1:]], env={**env, "FAKE_ARCH": "x86_64"}, capture_output=True, text=True, timeout=60)
            out = r.stdout + r.stderr
            started = pathlib.Path(d, "started").read_text() if pathlib.Path(d, "started").exists() else ""
            check(f"{label}: {' '.join(cmd)} stops with one line, nothing started",
                  r.returncode == 1 and want in out and len(out.strip().splitlines()) == 1 and not started, out + started)
            pathlib.Path(d, "started").unlink(missing_ok=True)
    r = subprocess.run(["bash", "-c", "source scripts/arch.sh; need_arm64 x; echo ok"], cwd=REPO, env={**env, "FAKE_ARCH": "arm64"}, capture_output=True, text=True)
    check("arm64: goes on", r.stdout.strip() == "ok", r.stdout)
left = REPO / ".tools/run/aws-zzarch"   # eks-stack.sh makes its (empty) state folder first
if left.is_dir():
    left.rmdir()
for c in CLEANUP:
    check(f"{c} never asks for arm64", "need_arm64" not in (REPO / c).read_text(), "")
print(f"RESULT {'PASS' if not bad else 'FAIL'} arch test ({n} checks, {bad} failing)")
sys.exit(1 if bad else 0)
