"""Load-ramp generator: RATE synthetic CEF lines per second for SECONDS seconds to the FlowPorts socket flow.

Runs in the cluster (k8s/jobs/ramp.yaml). Lines use the same format as scripts/probe.py, so flowports/pipelines/cef.p
parses them; cs1 is <RUN>-<seq> so the Kafka side can count exactly this step. Many lines go over one TCP connection
(a new connection each second): one line per connection is what back-pressured the socket source in FlowPorts 0.5.6
(README, Known behaviours). Prints 'SENT <n>' at the end; the n lines were all written to the socket without error.
"""
import os
import socket
import time

RATE = int(os.environ.get("RATE", "10"))
SECONDS = int(os.environ.get("SECONDS", "10"))
RUN = os.environ.get("RUN", "ramp")
HOST, PORT = os.environ.get("CEF_HOST", "flowports"), int(os.environ.get("CEF_PORT", "1515"))
my_ip = socket.gethostbyname(socket.gethostname())


def line(seq):
    now = time.time()
    ts = time.strftime("%b %d %H:%M:%S", time.gmtime(now))
    ext = (f"rt={int(now * 1000)} src={my_ip} dst=10.0.0.1 dpt=8080 requestMethod=GET request=/health?seq\\={seq} "
           f"requestClientApplication=lab-ramp act=alert cs1Label=probeRun cs1={RUN}-{seq:06d}")
    return f"<134>{ts} exampleids01 CEF:0|ExampleSec|ExampleIDS|1.0|100|HTTP allowed|3|{ext}\n"


sent = 0
start = time.time()
for sec in range(SECONDS):
    s = socket.create_connection((HOST, PORT), timeout=10)
    for tick in range(10):  # 10 slices per second, RATE/10 lines each (remainder in the last slice)
        n = RATE // 10 + (RATE % 10 if tick == 9 else 0)
        buf = "".join(line(sent + i + 1) for i in range(n))
        s.sendall(buf.encode())
        sent += n
        target = start + sec + (tick + 1) / 10
        time.sleep(max(0.0, target - time.time()))
    s.close()
print(f"SENT {sent} RATE {RATE} SECONDS {SECONDS} RUN {RUN} elapsed {time.time() - start:.1f}s", flush=True)
