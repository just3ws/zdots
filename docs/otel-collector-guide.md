---
id: otel-collector-guide
title: "Connecting to the Local OTel Collector"
purpose: Setup guide for routing telemetry from local applications through the local OTel Collector to Jaeger and rotated local files.
links:
  - id: architecture
    rel: related
  - id: readme
    rel: parent
---

# Connecting to the Local OTel Collector

This machine runs a bare-metal OpenTelemetry Collector (`otelcol-contrib`) that accepts telemetry from any local application. It sends traces to **Jaeger v2**, the native trace backend (`jaeger-ctl`, `zsvc jaeger`, UI at `jaeger.localhost` or `:16686`). It writes traces, metrics, and logs to rotated local files under `~/.local/state/zsh/`.

## Quick Start

```bash
export OTEL_EXPORTER_OTLP_ENDPOINT="http://127.0.0.1:4318"
export OTEL_EXPORTER_OTLP_PROTOCOL="http/protobuf"
export OTEL_SERVICE_NAME="your-service-name"
```

Set `OTEL_SERVICE_NAME` to your application's identity (e.g., `phalanx-server`, `my-api`). Each service must set its own name — the shell does NOT export a default.

**Important:** Always use `127.0.0.1`, not `localhost`. gRPC clients resolve `localhost` to IPv6 (`[::1]`) first, which fails on this setup.

## Endpoints

The collector accepts both **OTLP/gRPC** (port `4317`) and **OTLP/HTTP** (port `4318`).

### Architecture & Port Mapping

Apps and the shell send to the host collector, which forwards traces to Jaeger:

| Component | Layer | OTLP gRPC | OTLP HTTP | Purpose |
|-----------|-------|-----------|-----------|---------|
| **Host Collector** | Bare Metal (native) | `4317` | `4318` | Primary ingest for apps & shell |
| **Jaeger v2** | Bare Metal (native) | `14317` | n/a (UI `16686`) | Trace storage and query UI |

**Note:** The Host Collector listens on `127.0.0.1:4318` for HTTP so browser-based applications can reach it from local development origins without exposing telemetry ingestion on the LAN.

### CORS Support (Browser Apps)

The OTLP/HTTP receiver is configured with CORS enabled to allow direct trace export from browser-based tools:
- **Game Client:** `http://127.0.0.1:5173`
- **Admin Console:** `http://127.0.0.1:3003`
- **Localhost variants:** `http://localhost:5173`, `http://localhost:3003`

---

## Lifecycle & Management

The collector is managed as a macOS `launchd` service. Always use the provided wrapper script for consistent management:

```bash
bin/otel-collector status    # Check if running and get PID
bin/otel-collector stop      # Stop the background service
bin/otel-collector start     # Start and register with launchd
bin/otel-collector restart   # Stop and start (required after config changes)
bin/otel-collector validate  # Verify etc/otel-collector.yaml syntax
bin/otel-collector logs      # Tail the collector logs (~/.local/state/zsh/otel-collector.log)
```

**Config-drift guard:** `start` compares a hash of the compiled config against
the one the running process actually booted with. If a config edit was
compiled (via `validate`/`start`/`install`) but the live process never
restarted, `start` force-restarts it instead of leaving it running stale —
this is what silently ran the collector at `debug` log level for 8 days and
grew its log to 339M. `status` surfaces the same check as `config: current|stale`;
`validate` prints a one-line nag if the running process is stale.

| Component | Managed by | Auto-starts | Auto-restarts |
|-----------|-----------|-------------|---------------|
| OTel Collector | `bin/otel-collector` | Yes (login) | Yes (`KeepAlive`) |
| Jaeger v2 | `bin/jaeger-ctl` (`zsvc jaeger`) | Yes (login) | Yes (`KeepAlive`) |

---

## Sending Traces

Traces represent the lifecycle of a request or operation. Each trace contains spans with timing, attributes, and parent-child relationships.

### Using an OTel SDK (Recommended)

Most SDKs auto-instrument HTTP, database, and framework calls when configured with the endpoint:

**Node.js / TypeScript:**
```bash
OTEL_EXPORTER_OTLP_ENDPOINT=http://127.0.0.1:4318 \
OTEL_SERVICE_NAME=my-node-app \
node --require @opentelemetry/auto-instrumentations-node/register app.js
```

**Python:**
```bash
OTEL_EXPORTER_OTLP_ENDPOINT=http://127.0.0.1:4318 \
OTEL_SERVICE_NAME=my-python-app \
opentelemetry-instrument python app.py
```

**Go:**
```go
exporter, _ := otlptracehttp.New(ctx,
    otlptracehttp.WithEndpoint("127.0.0.1:4318"),
    otlptracehttp.WithInsecure(),
)
```

**Rust:**
```bash
OTEL_EXPORTER_OTLP_ENDPOINT=http://127.0.0.1:4318 \
OTEL_SERVICE_NAME=my-rust-app \
cargo run
```

### Using otel-cli (Shell Scripts / One-Off Spans)

```bash
OTEL_SERVICE_NAME=my-script \
OTEL_EXPORTER_OTLP_ENDPOINT=http://127.0.0.1:4317 \
otel-cli span --name "deploy.run" --attrs "env=staging,version=1.2.3"
```

> **Note:** otel-cli defaults to gRPC, so point it at port `4317`. SDK-based apps typically use HTTP on port `4318`.

### Using curl (Manual / Testing)

```bash
curl -X POST http://127.0.0.1:4318/v1/traces \
  -H "Content-Type: application/json" \
  -d '{
    "resourceSpans": [{
      "resource": {
        "attributes": [{"key": "service.name", "value": {"stringValue": "my-service"}}]
      },
      "scopeSpans": [{
        "spans": [{
          "traceId": "abcdef1234567890abcdef1234567890",
          "spanId": "1234567890abcdef",
          "name": "my.operation",
          "startTimeUnixNano": "1700000000000000000",
          "endTimeUnixNano": "1700000001000000000",
          "attributes": [
            {"key": "http.method", "value": {"stringValue": "GET"}},
            {"key": "http.status_code", "value": {"intValue": 200}}
          ]
        }]
      }]
    }]
  }'
```

**View in Jaeger:** open `https://jaeger.localhost`, pick the service, and search. Or look up a trace by ID.

---

## Sending Metrics

Metrics represent measurements over time: counters, gauges, and histograms.

### Using an OTel SDK

The same `OTEL_EXPORTER_OTLP_ENDPOINT` env var configures metrics export alongside traces. Most SDKs export both when auto-instrumentation is enabled.

To control the export interval:
```bash
export OTEL_METRIC_EXPORT_INTERVAL=5000  # milliseconds (default: 60000)
```

### Using curl (Manual / Testing)

```bash
curl -X POST http://127.0.0.1:4318/v1/metrics \
  -H "Content-Type: application/json" \
  -d '{
    "resourceMetrics": [{
      "resource": {
        "attributes": [{"key": "service.name", "value": {"stringValue": "my-service"}}]
      },
      "scopeMetrics": [{
        "metrics": [{
          "name": "http.request.duration",
          "unit": "ms",
          "histogram": {
            "dataPoints": [{
              "startTimeUnixNano": "1700000000000000000",
              "timeUnixNano": "1700000060000000000",
              "count": "150",
              "sum": 4500.0,
              "bucketCounts": ["10", "50", "60", "20", "10"],
              "explicitBounds": [10, 50, 100, 500]
            }],
            "aggregationTemporality": 2
          }
        }]
      }]
    }]
  }'
```

**Gauge example** (current value, e.g., queue depth):
```bash
curl -X POST http://127.0.0.1:4318/v1/metrics \
  -H "Content-Type: application/json" \
  -d '{
    "resourceMetrics": [{
      "resource": {
        "attributes": [{"key": "service.name", "value": {"stringValue": "my-service"}}]
      },
      "scopeMetrics": [{
        "metrics": [{
          "name": "queue.depth",
          "unit": "1",
          "gauge": {
            "dataPoints": [{
              "timeUnixNano": "1700000000000000000",
              "asInt": "42"
            }]
          }
        }]
      }]
    }]
  }'
```

**Where it lands:** `~/.local/state/zsh/collector-metrics.json` (OTLP JSON, 10 MB rotation). Search it by metric name, for example `jq` on `http.request.duration`.

---

## Sending Logs

Logs are structured or unstructured text records with severity, timestamp, and optional trace correlation.

### Using an OTel SDK

OTel log bridges connect your existing logger (e.g., Winston, Pino, Python `logging`, `slog`) to the collector. Logs are automatically correlated with the active trace context.

**Node.js** (Pino + OTel bridge):
```javascript
const { logs } = require('@opentelemetry/api-logs');
// With auto-instrumentation enabled, Pino logs are bridged automatically
```

**Python:**
```python
from opentelemetry._logs import set_logger_provider
from opentelemetry.sdk._logs import LoggerProvider
from opentelemetry.sdk._logs.export import BatchLogRecordProcessor
from opentelemetry.exporter.otlp.proto.http._log_exporter import OTLPLogExporter

provider = LoggerProvider()
provider.add_log_record_processor(
    BatchLogRecordProcessor(OTLPLogExporter(endpoint="http://127.0.0.1:4318/v1/logs"))
)
set_logger_provider(provider)

import logging
logging.basicConfig(level=logging.INFO)
logging.info("This log is sent to the collector")
```

### Using curl (Manual / Testing)

```bash
curl -X POST http://127.0.0.1:4318/v1/logs \
  -H "Content-Type: application/json" \
  -d '{
    "resourceLogs": [{
      "resource": {
        "attributes": [{"key": "service.name", "value": {"stringValue": "my-service"}}]
      },
      "scopeLogs": [{
        "logRecords": [{
          "timeUnixNano": "1700000000000000000",
          "severityNumber": 9,
          "severityText": "INFO",
          "body": {"stringValue": "User login successful"},
          "attributes": [
            {"key": "user.id", "value": {"stringValue": "u-12345"}},
            {"key": "http.method", "value": {"stringValue": "POST"}}
          ]
        }]
      }]
    }]
  }'
```

**Severity levels:** TRACE=1, DEBUG=5, INFO=9, WARN=13, ERROR=17, FATAL=21.

**Correlating logs with traces:** Add `traceId` and `spanId` fields to the log record. Then a search for the trace ID finds both the log lines and the trace in Jaeger:
```json
{
  "timeUnixNano": "1700000000000000000",
  "severityNumber": 9,
  "severityText": "INFO",
  "body": {"stringValue": "Processing request"},
  "traceId": "abcdef1234567890abcdef1234567890",
  "spanId": "1234567890abcdef"
}
```

**Where it lands:** `~/.local/state/zsh/collector-logs.json` (OTLP JSON, 10 MB rotation). `grep <trace_id>` finds the log lines for a trace.

---

## What Happens to Your Telemetry

The collector enriches all signals with host metadata (`host.name`, `host.arch`, `os.type`) via `resourcedetection`, then batches and routes them:

```
Your App ──OTLP/gRPC──→ Collector (127.0.0.1:4317)
        ──OTLP/HTTP──→          (127.0.0.1:4318)
                            │
Host Metrics ──────────────→│  (CPU, memory, disk, network — every 15s)
                            │
                            ├──→ Traces ──→ File (collector-traces.json, 10MB rotation)
                            │          └──→ Jaeger v2 (OTLP gRPC :14317)
                            │          └──→ Span Metrics (auto-generates RED metrics)
                            │
                            ├──→ Metrics ──→ File (collector-metrics.json, 10MB rotation)
                            │
                            └──→ Logs ─────→ File (collector-logs.json, 10MB rotation)
```

### Active Collection (No App Changes Required)

The collector automatically scrapes:
- **Host metrics**: CPU utilization, memory utilization, disk, filesystem, load average, network I/O, paging, and process counts (every 15s)

These land in `collector-metrics.json` without any application instrumentation.

> The `docker_stats` receiver was removed when observability went native (Z-134) —
> Colima is no longer in the observability path. Re-add it on a box that runs
> container workloads worth monitoring.

### Span Metrics (Automatic RED Metrics)

The `spanmetrics` connector automatically derives **Rate**, **Error rate**, and **Duration** histogram metrics from every trace span. These appear as `traces_span_metrics_*` metric streams with no additional instrumentation — if you send traces, you get metrics for free.

**Volume tuning (Z-156).** "For free" still has a storage cost — the duration
histogram series is the highest-volume metric the collector produces. The
connector is tuned to keep it bounded:

- `exemplars: false` — exemplars attach trace IDs to every histogram point and
  were the dominant storage multiplier (~60% of stored telemetry, ~2 GB/day).
  Jump from a metric to a trace via the trace search instead.
- `metrics_flush_interval: 60s` (not 5s) — ~12× fewer data points per series;
  RED metrics resolve at 1 minute, which is ample for a single-developer box.

- Duration buckets run from 5ms to 10m. A 10s top bucket put every run of a
  long job (a test suite, a data sync) in the overflow bucket; five buckets
  from 30s to 10m let those jobs be ranked (`tests/otel_spanmetrics.bats`).

All RED series and latency buckets are retained — only waste is removed. If
stored telemetry grows, see `docs/storage-hygiene.md` and the `/telemetry-volume`
runbook.

### Work-Extension Pipelines (`otel.d`)

A fragment in `$ZDOTS_WORK_EXT/otel.d/*.yaml` can add a tenant's own telemetry
handling without touching this public config. `zdots-otel-phi-compile` merges it
at compile time.

```yaml
spanmetrics_dimensions: [pv.gate_id]   # appended to the spanmetrics connector
extend:
  processors:
    filter/mine:                       # any processor type, new names only
      traces:
        span: ['resource.attributes["service.name"] != "my-tool"']
  exporters:
    file/mine:                         # file or debug only
      path: "${env:HOME}/.local/state/zsh/collector-mine.json"
  pipelines:
    traces/mine:                       # <signal>/<name>, no receivers
      processors: [filter/mine]
      exporters: [file/mine]
```

The rules are enforced (`tests/otel_work_ext.bats`):

- Additive only. A processor, exporter or pipeline name the base already has is
  refused.
- An extension pipeline is fed from the base pipeline of its signal through a
  `forward/ext-<signal>` connector, so it sees telemetry after the PHI scrub. It
  gets `redaction/phi` too, and can't set receivers or be a `/diag` tap.
- Extension exporters are `file` or `debug`: nothing leaves the machine through
  an extension.
- Each added spanmetrics dimension multiplies the duration series. Add only
  low-cardinality attributes.

## Viewing Your Data

- **Jaeger:** https://jaeger.localhost (or http://127.0.0.1:16686). No login.
  - **Traces:** pick a service and search, or look up a trace by ID.
- **Logs:** `~/.local/state/zsh/collector-logs.json`. Search by service, severity, or trace ID.
- **Metrics:** `~/.local/state/zsh/collector-metrics.json`. Search by metric name.
- **Correlations:** logs carry `traceId`/`spanId`, so a trace ID finds both the trace and its logs.

## Validate the whole pipeline

`otel-smoke --verify` emits one correlated scenario across all three pillars
(5-span trace with events/link/error, gauge+counter+histogram metrics, and wide
trace-correlated logs). It then confirms the trace is in Jaeger and its logs are
in `collector-logs.json`.

## Lifecycle

The collector is managed as a macOS `launchd` service for reliability and persistence.

| Component | Managed by | Auto-starts | Auto-restarts |
|-----------|-----------|-------------|---------------|
| OTel Collector | `bin/otel-collector` (`launchd`) | Yes (login) | Yes (`KeepAlive`) |
| Jaeger v2 | `bin/jaeger-ctl` (`launchd`) | Yes (login) | Yes (`KeepAlive`) |

### Management Commands

Always use the wrapper script for consistent service management:

```bash
bin/otel-collector status    # Check if running and get PID
bin/otel-collector stop      # Stop the background service
bin/otel-collector start     # Start the background service
bin/otel-collector restart   # Restart (useful after config changes)
bin/otel-collector validate  # Verify etc/otel-collector.yaml syntax
bin/otel-collector logs      # Tail the collector logs
```

## Validation

To verify the collector is correctly receiving and processing telemetry:

1. **Check Status**: `bin/otel-collector status`
2. **Send Test Span**:
   ```bash
   OTEL_SERVICE_NAME=zdots-test \
   OTEL_EXPORTER_OTLP_ENDPOINT=127.0.0.1:4317 \
   otel-cli span --name "test-operation"
   ```
3. **Verify in Logs**: `bin/otel-collector logs` should show "info Traces" with "spans: 1".
4. **Verify in File**: Check `~/.local/state/zsh/collector-traces.json` for the `zdots-test` entry.
