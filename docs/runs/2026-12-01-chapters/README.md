# Chapters 6-10, run on 2026-12-01

One run on a laptop (Apple silicon, colima profile `mm-local`, k3s v1.35.0+k3s1, `TRAINEE=t01`, Kafka destination
only). Chapters were run in order; each chapter started from an empty cluster:

    scripts/mm/check-clean.sh
    scripts/mm/chapter.sh N            # applies k8s/chapters/ch06 ... chNN, each on top of the last
    CHAPTER=N scripts/mm/load-ramp.sh  # chapter 10 also: scripts/mm/broker-drill.sh
    scripts/mm/teardown.sh
    scripts/mm/verify-empty.sh

Then the full stack in one apply (`scripts/mm/up.sh`, `k8s/overlays/local`) with the same checks (`full-*`).
Files are the scripts' unedited output, named `chNN-<step>-<script>.txt`.

| Chapter | load-ramp | Extra |
|---|---|---|
| 6 | Kafka producer, acks=all: 100 / 1000 / 10000 produced = offset delta | |
| 7 | CEF lines: 100 / 1000 / 10000 sent = FlowPorts sent = Kafka records | |
| 8 | HTTP requests: 50 / 200 answered = server spans in Kafka | |
| 9 | HTTP requests: 50 / 200 = server spans = NetFlowScout wire events | probe join 3/3 (not copied here) |
| 10 | CEF lines as chapter 7 | broker drill: 3000 sent, 3000 in Kafka, 0 duplicates, offsets 11114-14113 contiguous across the broker pod restart |
| full stack | CEF lines as chapter 7 | probe join 3/3 (not copied here) |

check-clean and verify-empty printed `RESULT PASS` before and after every chapter.
