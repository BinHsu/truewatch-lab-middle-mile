#!/usr/bin/env python3
"""Configure FlowPorts in namespace mm-<trainee> with the lab's own scripts/flowports-setup.py, then hand the source
tokens to the cluster as the Secret fp-tokens (read by DataKit and NetFlowScout).

    TRAINEE=t01 python3 scripts/mm/fp-setup.py [--kafka-only]

Differences from compose, and only these: the admin API is reached through `kubectl port-forward` (FP_ADMIN, set by
scripts/mm/up.sh), the one-time setup token is read with `kubectl exec`, and the state directory is
.tools/run/<trainee>/ instead of .lab/ (git-ignored, mode 0700). Never paste that directory or DataKit's log.
"""
import importlib.util
import os
import pathlib
import subprocess
import sys
import time

ROOT = pathlib.Path(__file__).resolve().parent.parent.parent
TRAINEE = os.environ.get("TRAINEE", "t01")
NS, CTX = f"mm-{TRAINEE}", "colima-" + os.environ.get("MM_PROFILE", "mm-local")
STATE = ROOT / ".tools" / "run" / TRAINEE
KUBECTL = [str(ROOT / ".tools" / "bin" / "kubectl"), "--context", CTX, "-n", NS]
if os.environ.get("MM_TARGET", "local") == "eks":  # week 3: the EKS cluster's kubeconfig from scripts/aws/eks-updown.sh
    KUBECTL = [str(ROOT / ".tools" / "bin" / "kubectl"), "--kubeconfig",
               str(ROOT / ".tools" / "run" / f"aws-{TRAINEE}" / "kubeconfig"), "-n", NS]

# Chapter 13: the TrueWatch destination's URL and token may come from an env file outside this repository
# (TW_ENV_FILE=<path>, holding DATAWAY_URL and the token under DATAWAY_TOKEN or the name in TW_TOKEN_VAR). The values
# go only into the process environment that scripts/flowports-setup.py reads; they are never printed or written here.
if os.environ.get("TW_ENV_FILE"):
    _want = {"DATAWAY_URL": "DATAWAY_URL", os.environ.get("TW_TOKEN_VAR", "DATAWAY_TOKEN"): "DATAWAY_TOKEN"}
    for _line in pathlib.Path(os.environ["TW_ENV_FILE"]).read_text().splitlines():
        _k, _, _v = _line.partition("=")
        if _k.strip() in _want and _v.strip():
            os.environ[_want[_k.strip()]] = _v.strip().strip('"').strip("'")
    if "--kafka-only" not in sys.argv and not (os.environ.get("DATAWAY_URL") and os.environ.get("DATAWAY_TOKEN")):
        sys.exit("FAILED: TW_ENV_FILE has no DATAWAY_URL and token (names checked only; values are never printed)")

sys.path.insert(0, str(ROOT / "scripts"))
import fpapi  # noqa: E402

spec = importlib.util.spec_from_file_location("fpsetup", ROOT / "scripts" / "flowports-setup.py")
fpsetup = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fpsetup)


def setup_token():
    for _ in range(60):
        r = subprocess.run(KUBECTL + ["exec", "deploy/flowports", "--", "cat", "/data/manager/setup-token"],
                           capture_output=True, text=True)
        if r.returncode == 0 and r.stdout.strip():
            return r.stdout.strip()
        time.sleep(1)
    sys.exit("FAILED: no setup token in deploy/flowports after 60 s")


STATE.parent.mkdir(parents=True, exist_ok=True)
fpsetup.LAB = STATE
fpapi.LAB = STATE
fpsetup.setup_token = setup_token
sys.argv = [sys.argv[0]] + sys.argv[1:]
fpsetup.main()


def env_value(name, key):
    for line in (STATE / name).read_text().splitlines():
        if line.startswith(key + "="):
            return line.split("=", 1)[1]
    sys.exit(f"FAILED: {key} missing in {name}")


secret = subprocess.run(
    KUBECTL + ["create", "secret", "generic", "fp-tokens", "--dry-run=client", "-o", "yaml",
               "--from-literal=ENV_DATAWAY=" + env_value("datakit.env", "ENV_DATAWAY"),
               "--from-literal=NETFLOWSCOUT_DATAWAY_TOKEN=" + env_value("nfs.env", "NETFLOWSCOUT_DATAWAY_TOKEN")],
    capture_output=True, text=True, check=True).stdout
r = subprocess.run(KUBECTL + ["apply", "-f", "-"], input=secret, capture_output=True, text=True)
if r.returncode != 0:
    sys.exit("FAILED: apply Secret fp-tokens: " + r.stderr[:300])
subprocess.run(KUBECTL + ["label", "--overwrite", "secret", "fp-tokens", f"Owner={TRAINEE}",
                          "Purpose=truewatch-lab-middle-mile"], check=True, capture_output=True)
print(f"PASS Secret fp-tokens in {NS} (values not printed)")
