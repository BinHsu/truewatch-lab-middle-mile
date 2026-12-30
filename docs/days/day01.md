# Day 1: DataWay, the shortest path

Chapter 1 (week 1). Commands, in order: the first-mile lab, [Chapter by chapter](https://github.com/BinHsu/truewatch-lab-first-mile/tree/v0.4.1#chapter-by-chapter-the-commands); goal and mapping: [the plan](../middle-mile-plan.md). Fill this page in at the end of the day.

## What I learned today

Each item is something you can now do; tick it only when that day's `PASS` output shows it.

1. Write a metric and a log to a workspace over HTTP with a token, and say which part of the URL is the secret (the run's rows are found).
2. Pass `check-credentials.sh` before the first emit, and run any emit with `--dry-run` first and read what would be sent.
3. Find the run's rows by marker and count them: `load-ramp.sh` prints points sent = points found for each step.
4. Prove the laptop is clean: `verify-empty.sh` prints `RESULT PASS` after `down --volumes`.

My notes (what surprised me, what I would do differently):

-

## What competitors call it

| TrueWatch concept | Datadog | Grafana / Prometheus / Loki / Tempo | Elastic | Splunk | OpenTelemetry |
|---|---|---|---|---|---|
| DataWay (HTTP ingest endpoint of a workspace) | [Logs API intake](https://docs.datadoghq.com/api/latest/logs/) | [Loki push API](https://grafana.com/docs/loki/latest/reference/loki-http-api/); [Prometheus remote write](https://prometheus.io/docs/specs/prw/remote_write_spec/) | [Elasticsearch REST APIs (bulk)](https://www.elastic.co/docs/reference/elasticsearch/rest-apis) | [HTTP Event Collector](https://help.splunk.com/en/splunk-enterprise/get-started/get-data-in/10.6/get-data-with-http-event-collector/set-up-and-use-http-event-collector-in-splunk-web) | [OTLP/HTTP](https://opentelemetry.io/docs/specs/otlp/) |
| DQL (query language) | [Search syntax](https://docs.datadoghq.com/logs/explorer/search_syntax/) | [PromQL](https://prometheus.io/docs/prometheus/latest/querying/basics/); [LogQL](https://grafana.com/docs/loki/latest/query/); [TraceQL](https://grafana.com/docs/tempo/latest/traceql/) | [ES|QL](https://www.elastic.co/docs/reference/query-languages/esql) | [SPL](https://help.splunk.com/en/splunk-enterprise/search/search-manual/10.6/search-overview/get-started-with-search) | — |

Each name links to the vendor's own documentation page (checked 2026-12-01). The names are the nearest equivalent, not a feature-for-feature match. **—** means no equivalent page was found in that vendor's docs during that check; it is not a claim that none exists.
