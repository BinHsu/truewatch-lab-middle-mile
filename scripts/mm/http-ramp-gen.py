"""HTTP ramp generator (chapters 8 and 9): RATE GET /health requests per second for SECONDS seconds to the test app.

Runs in the cluster (k8s/jobs/http-ramp.yaml). Each request carries a traceparent whose trace id starts with
5eed<MARKER>, so the Kafka side can count exactly this step: one server span per request (chapter 8) and one
NetFlowScout http_request wire event per request (chapter 9). Prints 'SENT <n>' at the end: n requests answered
with HTTP 200. A request that failed is printed as ERR and not counted.
"""
import os
import time
import urllib.request

RATE = int(os.environ.get("RATE", "5"))
SECONDS = int(os.environ.get("SECONDS", "10"))
MARKER = os.environ.get("MARKER", "e1")  # four hex characters, new one per step
APP = os.environ.get("APP_URL", "http://app:8080")

sent = errs = 0
start = time.time()
for i in range(1, RATE * SECONDS + 1):
    tid = f"5eed{MARKER}{'0' * 18}{i:06d}"
    h = {"traceparent": f"00-{tid}-{'cd' * 7}{i % 256:02x}-01", "User-Agent": "lab-http-ramp"}
    try:
        with urllib.request.urlopen(urllib.request.Request(f"{APP}/health?seq={i}", headers=h), timeout=10) as r:
            if r.status == 200:
                sent += 1
            else:
                errs += 1
                print("ERR", i, r.status, flush=True)
    except Exception as e:  # noqa: BLE001 - record and continue
        errs += 1
        print("ERR", i, e, flush=True)
    time.sleep(max(0.0, start + i / RATE - time.time()))
print(f"SENT {sent} ERRORS {errs} RATE {RATE} SECONDS {SECONDS} MARKER {MARKER} elapsed {time.time() - start:.1f}s", flush=True)
