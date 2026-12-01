#!/usr/bin/env python3
"""Print '<sent> <pending>' for one FlowPorts flow and destination (default lab-cef -> lab-kafka), read through the
admin API (FP_ADMIN) with the API key in .tools/run/<trainee>/admin.json. Used by load-ramp.sh."""
import os
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent.parent
sys.path.insert(0, str(ROOT / "scripts"))
import fpapi  # noqa: E402

fpapi.LAB = ROOT / ".tools" / "run" / os.environ.get("TRAINEE", "t01")
flow = sys.argv[1] if len(sys.argv) > 1 else "lab-cef"
dest = sys.argv[2] if len(sys.argv) > 2 else "lab-kafka"
api = fpapi.Client.from_lab()
st, obs = api.call("GET", f"/api/v1/flows/{flow}/observe")
st2, dlv = api.call("GET", f"/api/v1/flows/{flow}/delivery")
if st != 200 or st2 != 200:
    sys.exit(f"FAILED observe/delivery HTTP {st}/{st2}")
sent = sum(t.get("sent", 0) for t in obs.get("targets", []) if t["destination_id"] == dest)
pend = sum(c.get("pending", 0) for w in dlv or [] for c in w.get("channels", []) if c["destination_id"] == dest)
print(sent, pend)
