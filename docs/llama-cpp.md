---
id: llama-cpp
title: "llama.cpp — Local AI Runtime"
purpose: Complete reference for the llama.cpp inference server, llama-ctl interface, and ai-models.yaml configuration.
links:
  - id: storage-hygiene
    rel: related
  - id: readme
    rel: parent
---

# llama.cpp — Local AI Runtime

`llama.cpp` is the primary local inference runtime. All AI features in Zdots
(`ai` function, `history-analyze --ai`, `?` shell assistant) route through a
local `llama-server` binary via its OpenAI-compatible HTTP API on port 11500.

For model selection, the separate embedding and Apple paths, and a dated
inventory with exact metadata and file hashes, see
[Local Model Architecture and Implementation](local-model-architecture.md).

**Managed by** `bin/llama-ctl` — a single control script for install, lifecycle,
model management, and config.
**Configured by** `etc/ai-models.yaml` — the single source of truth for all
server flags, model profiles, and the active default profile.
**Supervised by** launchd (`RunAtLoad + KeepAlive`) — auto-starts on login,
restarts on crash with a 10-second throttle.
**Wired via** `ZDOTS_SERVICE_AI=llama-cpp` in `.zdots.env`.

---

## First-Time Setup

```sh
llama-ctl server install  # brew install llama.cpp; write plist
# Add HUGGINGFACE_TOKEN to .zdots.env or .env for gated downloads
llama-ctl model-download  # download active profile's GGUF (~4.7GB)
llama-ctl server install  # re-register plist with real model path; auto-starts
llama-ctl server status   # verify
```

After the second `install`, the server runs automatically on every login.

---

## llama-ctl Command Reference

### Service Lifecycle

| Command | What it does |
|---|---|
| `llama-ctl server install` | Install binary (Homebrew), write launchd plist, auto-start if model present |
| `llama-ctl server start` | Load launchd service |
| `llama-ctl server stop` | Unload launchd service |
| `llama-ctl server restart` | Stop, wait 1s, start |
| `llama-ctl server status` | launchd state + health endpoint + active model |
| `llama-ctl server health` | Exit 0 if up, exit 1 if down |
| `llama-ctl server logs` | `tail -f` the server log |
| `llama-ctl server config` | Dump all resolved server configuration values |
| `llama-ctl server validate`| Validate etc/ai-models.yaml (requires yq) |
| `llama-ctl embed install` | Download embed model; write embedding plist; start server |
| `llama-ctl embed start` | Load embedding launchd service |
| `llama-ctl embed stop` | Unload embedding launchd service |
| `llama-ctl embed status` | Status of the embedding server |

*Note: Legacy commands (e.g., `llama-ctl install`, `llama-ctl install-embed`) remain supported for backward compatibility but are deprecated.*

**`install` auto-reload behavior:** `install` unloads any running service, writes
a fresh plist from `etc/ai-models.yaml`, then loads the service — but only if
the active model file exists. If the model is missing it prints instructions
instead of starting, which would otherwise trigger a crash loop.

**Service management:**

```sh
llama-ctl server start
llama-ctl server stop
llama-ctl server status
llama-ctl server logs
```

### Model Management

| Command | What it does |
|---|---|
| `llama-ctl model-download` | Download active profile's GGUF from HuggingFace. Verifies SHA256 against `lib/llama-models.sha256` after download. |
| `llama-ctl model-verify` | Verify active model file's SHA256 against the tracked manifest. Hard-fails on mismatch. |
| `llama-ctl hydrate` | Alias for `model-download` |
| `llama-ctl model-list` | List downloaded GGUFs with sizes; marks active model |
| `llama-ctl model-switch <p>` | Print step-by-step instructions to switch to profile `<p>` |
| `llama-ctl model-prune` | Delete all GGUFs not matching the active profile |
| `llama-ctl df` | Disk usage summary for the model directory |

**Switching profiles:**

```sh
llama-ctl model-switch constrained   # prints instructions
# then follow the printed steps:
ZDOTS_AI_PROFILE=constrained llama-ctl model-download
# edit .zdots.env: export ZDOTS_AI_PROFILE=constrained
ZDOTS_AI_PROFILE=constrained llama-ctl server install
llama-ctl model-prune                # reclaim disk
```

**External model storage** (recommended on 256GB primary disk):

```sh
# In .zdots.env:
export ZDOTS_AI_MODELS_DIR=/Volumes/External/llama-models
```

### Environment Variables

| Variable | Default | Description |
|---|---|---|
| `ZDOTS_AI_PROFILE` | `default_profile` from yaml | Active model profile |
| `ZDOTS_AI_MODELS_DIR` | `~/.local/share/llama-cpp/models` | GGUF storage root |

`ZDOTS_AI_PROFILE` overrides `default_profile` in `etc/ai-models.yaml`. When
unset, `llama-ctl` reads `default_profile` from the yaml file, so the yaml is
the single source of truth for the default.

---

## Configuration: `etc/ai-models.yaml`

All server startup flags and model profiles are defined here. After any change,
regenerate the plist and restart the server with one command:

```sh
llama-ctl server install
```

### Profile Fields

Each entry under `profiles:` defines a named model configuration.

| Field | Required | Description |
|---|---|---|
| `model_file` | yes | GGUF filename on disk (under `ZDOTS_AI_MODELS_DIR`) |
| `hf_repo` | yes | HuggingFace repo slug for `model-download` |
| `size_gb` | yes | Approximate disk footprint (informational) |
| `ctx_size` | yes | `--ctx-size` passed to `llama-server` |
| `n_gpu_layers` | yes | `--n-gpu-layers`; 99 = full Metal offload on M4 |
| `description` | no | Usage guidance string |

### Profiles

| Profile | Model | Size | `ctx_size` | Use |
|---|---|---|---|---|
| `qwen3-8b` | Qwen_Qwen3-8B-Q4_K_M.gguf | ~5.4GB | 32768 | Home default |
| `qwen3-14b` | Qwen_Qwen3-14B-Q4_K_M.gguf | ~8.5GB | 32768 | Optional larger model |
| `standard` | qwen2.5-coder-7b-instruct-q4_k_m.gguf | ~4.7GB | 32768 | Rollback profile |
| `llama-3.1` | Meta-Llama-3.1-8B-Instruct-Q4_K_M.gguf | ~4.9GB | 16384 | Optional instruction model |
| `constrained` | qwen2.5-coder-1.5b-instruct-q4_k_m.gguf | ~1.1GB | 32768 | Low-memory profile |
| `work-light` | Qwen_Qwen3-4B-Instruct-2507-Q4_K_M.gguf | ~2.5GB | 16384 | Work default |
| `work-light-phi` | microsoft_Phi-4-mini-reasoning-Q4_K_M.gguf | ~2.5GB | 16384 | Comparison profile |
| `embed` | nomic-embed-text-v2-moe.Q8_0.gguf | ~0.52GB | 512 | Dedicated embeddings |

Sizes above are registry estimates, not measured file lengths. Declared
profiles are not necessarily installed; use `llama-ctl model-list` to inspect
the local store.

### Server Fields

All fields live under `server:` and map directly to `llama-server` flags.
Fields marked **conditional** are only added to the plist when their value is
non-default (e.g. `true`, non-zero, non-empty).

| Field | Default in yaml | Flag | Conditional | Description |
|---|---|---|---|---|
| `host` | `127.0.0.1` | `--host` | no | Bind address |
| `port` | `11500` | `--port` | no | Listen port |
| `parallel` | `1` | `--parallel` | no | Concurrent decode slots; profiles can override this |
| `batch_size` | `2048` | `--batch-size` | no | Logical max tokens per scheduling cycle |
| `ubatch_size` | `2048` | `--ubatch-size` | no | Physical tokens per Metal kernel dispatch; embedding inputs must fit entirely within this limit |
| `cache_type_k` | `q8_0` | `--cache-type-k` | no | KV cache K dtype; q8_0 saves ~1GB vs f16 |
| `cache_type_v` | `q8_0` | `--cache-type-v` | no | KV cache V dtype |
| `cache_reuse` | `256` | `--cache-reuse` | yes (non-zero) | Min prefix length (tokens) to trigger KV reuse |
| `n_predict` | `-1` | `--predict` | yes (non -1) | Per-request generation cap; -1 = unlimited |
| `alias` | `"local"` | `--alias` | yes (non-empty) | Stable API-facing model name |
| `embeddings` | `false` | `--embeddings` | yes (true) | Chat server setting; dedicated embeddings run on port 11501 |
| `pooling` | `mean` | `--pooling` | with embeddings | Token vector pooling strategy |
| `flash_attn` | `true` | `--flash-attn on` | yes (true) | Flash Attention; 2–4x KV cache reduction |
| `metrics` | `true` | `--metrics` | yes (true) | Prometheus endpoint at `/metrics` |

**`batch_size` vs `ubatch_size`:** `batch_size` (logical) is the scheduler's
upper bound on tokens per cycle. `ubatch_size` (physical) is the tokens
dispatched per Metal kernel call. For autoregressive generation these are
independent — long prompts are naturally chunked across multiple ubatch calls.
For `/v1/embeddings` requests they are not independent: the entire input
sequence must fit within a single ubatch dispatch because mean/cls pooling
requires all token vectors simultaneously. If input tokens > `ubatch_size`,
llama-server returns HTTP 500 (`"input too large to process"`). Both values are
set to 2048 so embedding inputs up to ~1500 words succeed. Tools that call the
embeddings endpoint should read `llama-ctl server config --json` and respect
`ubatch_size` as the hard maximum input length.

**Logging:** `--log-file` is intentionally absent from the plist. The server
writes to stderr; launchd captures it via `StandardErrorPath`. Using both routes
to the same file causes double-written lines.

**Crash loop protection:** The plist includes `ThrottleInterval: 10` so launchd
waits 10 seconds between restart attempts on repeated fast exits (OOM, missing
model file, bad flag).

---

## API Endpoints

The server exposes an OpenAI-compatible API. All endpoints are on
`http://127.0.0.1:11500` by default.

| Endpoint | Method | Description |
|---|---|---|
| `/health` | GET | `{"status":"ok"}` when ready; 503 while loading |
| `/v1/models` | GET | Lists loaded model; `id` reflects the configured `alias` |
| `/v1/chat/completions` | POST | OpenAI-compatible chat completions |
| `/v1/completions` | POST | OpenAI-compatible raw completions |
| `/v1/embeddings` | POST | OpenAI-compatible text embeddings |
| `/metrics` | GET | Prometheus-format metrics (prefix: `llamacpp:`) |
| `/slots` | GET | Current slot state (debug) |
| `/props` | GET | Server properties: slot count, model path, chat template |

**Model name in requests:** Always use `model: "local"` (the configured alias).
This survives profile switches — the underlying GGUF filename changes, but
`"local"` always resolves to whatever is loaded.

**Known external consumer:** wwworkremote/wwworkremote's background job worker calls
`POST /v1/chat/completions` directly (confirmed via a collected trace, 2026-08-17) —
don't kill/restart llama-server without checking `zsvc status` for in-flight
callers outside this repo.

---

## Embeddings

The `/v1/embeddings` endpoint is enabled by default. The current `max-accuracy` model (`Qwen2.5-Coder-7B-Instruct`) provides embeddings with a dimension size of **3584**.

```sh
# Quick test — confirm dimensions
curl -sf http://127.0.0.1:11500/v1/embeddings \
  -H "Content-Type: application/json" \
  -d '{"model":"local","input":"hello world"}' | jq '.data[0].embedding | length'

# Batch input
curl -sf http://127.0.0.1:11500/v1/embeddings \
  -H "Content-Type: application/json" \
  -d '{"model":"local","input":["first document","second document"]}' \
  | jq '[.data[].embedding | length]'
```

**Pooling:** `mean` pools all token vectors into one fixed-length vector using
L2-normalised mean. Correct for nomic-embed and most transformer embedding
models. `cls` uses the first token; `last` uses the last.

**Chat model vs dedicated embed model:** The `standard` profile (Qwen2.5-Coder)
produces embeddings but is not trained for the task — quality is adequate for
simple use cases. The `embed` profile (`nomic-embed-text-v1.5`, 274MB) is
purpose-built and produces significantly better vectors for semantic search
and RAG.

**Running both simultaneously** (chat + dedicated embeddings):

```sh
# Start a second server on port 8081 for embeddings only
llama-server \
  --model "$ZDOTS_AI_MODELS_DIR/nomic-embed-text-v1.5.Q8_0.gguf" \
  --port 8081 --embeddings --pooling mean --n-gpu-layers 99 --ctx-size 2048

# Or switch the managed server to the embed profile
ZDOTS_AI_PROFILE=embed llama-ctl server install
```

---

## Tool Integration

### Capability discovery

Three tools expose everything a service or AI needs to integrate:

```sh
llama-caps              # terminal capability report
llama-caps --json       # machine-readable capability document
llama-caps --md         # markdown — paste into an AI session
llama-caps --md | pbcopy
```

`llama-caps --json` is the preferred bootstrap source. It includes the full
capability matrix, client config snippets, constraint values, and pointers to
the MCP server and integration tests.

The `llama-mcp` server exposes local inference tools to configured MCP clients.
Its tools:

| Tool | Purpose |
|---|---|
| `llama_capabilities` | Full capability + integration guide |
| `llama_health` | Live health check |
| `llama_config` | Resolved server config with capacity limits |
| `llama_run_test` | Run integration test suite (quick or full) |
| `llama_integration_snippet` | Working code for ruby_llm / python / node / curl |

### Server configuration

`llama-ctl server config --json` outputs the fully-resolved server configuration as
JSON. Any tool that talks to the local llama-server can read this once at
startup to self-configure rather than hard-coding values.

```sh
llama-ctl server config           # human-readable
llama-ctl server config --json    # machine-readable
```

Example JSON output:

```json
{
  "profile":      "standard",
  "endpoint":     "http://127.0.0.1:11500",
  "host":         "127.0.0.1",
  "port":         11500,
  "model_file":   "Qwen2.5-Coder-7B-Instruct-Q4_K_M.gguf",
  "model_path":   "/Users/you/.local/share/llama-cpp/models/Qwen2.5-Coder-7B-Instruct-Q4_K_M.gguf",
  "alias":        "local",
  "ctx_size":     32768,
  "n_gpu_layers": 99,
  "parallel":     2,
  "batch_size":   2048,
  "ubatch_size":  2048,
  "cache_type_k": "q8_0",
  "cache_type_v": "q8_0",
  "n_predict":    2048,
  "cache_reuse":  256,
  "embeddings":   true,
  "pooling":      "mean",
  "flash_attn":   true,
  "metrics":      true
}
```

**Key fields for tool authors:**

| Field | How to use it |
|---|---|
| `endpoint` | Base URL for all API calls |
| `alias` | Always use this as `model` in requests — survives profile switches |
| `ubatch_size` | Hard maximum input tokens for a single `/v1/embeddings` request |
| `batch_size` | Scheduler token budget per cycle; embedding input must be ≤ this |
| `ctx_size` | Total context window; chat history + prompt must fit within this |
| `n_predict` | Max generation tokens per request; -1 means unlimited |
| `parallel` | Number of concurrent request slots |
| `embeddings` | `true` means `/v1/embeddings` is available |

**Ruby/Rails example (e.g. RubyLLM):**

```ruby
config = JSON.parse(`llama-ctl server config --json`)
# Respect the physical batch limit when chunking documents for embedding
MAX_EMBED_TOKENS = config['ubatch_size']   # 2048
ENDPOINT         = config['endpoint']      # http://127.0.0.1:11500
MODEL_ALIAS      = config['alias']         # "local"
```

---

## Flash Attention

`--flash-attn on` is enabled by default. On Apple Silicon, this reduces KV
cache memory by 2–4x by fusing the attention computation into a single kernel
pass. Meaningfully improves throughput at longer context sizes (32K tokens).

No quality change — purely a memory and throughput optimisation.

To disable (e.g., if you observe inference anomalies):

```yaml
# etc/ai-models.yaml server:
flash_attn: false
```

Then `llama-ctl server install` to apply.

---

## Metrics

Prometheus-format metrics are available at `/metrics` (enabled by default).

```sh
curl -sf http://127.0.0.1:11500/metrics | grep '^llamacpp:'
```

Key metrics (prefix: `llamacpp:`):

| Metric | Type | Description |
|---|---|---|
| `llamacpp:prompt_tokens_total` | counter | Prompt tokens processed |
| `llamacpp:tokens_predicted_total` | counter | Generation tokens produced |
| `llamacpp:prompt_seconds_total` | counter | Time spent on prompt ingestion |
| `llamacpp:n_decode_total` | counter | Total `llama_decode()` calls |
| `llamacpp:n_busy_slots_per_decode` | counter | Avg busy slots per decode call |
| `llamacpp:requests_processing` | gauge | Requests currently in flight |
| `llamacpp:requests_deferred` | gauge | Requests waiting for a free slot |

The local otelcol has no scrape job for this endpoint. Read it directly with
`curl -s http://127.0.0.1:11500/metrics`. See `docs/otel-collector-guide.md` for
what the collector does collect.

---

## Provider Integration

`providers/ai/llama-cpp.zsh` is the Zdots AI provider. It:

1. Reads `etc/ai-models.yaml` at shell init to set `ZDOTS_AI_ENDPOINT` and
   `ZDOTS_AI_MODEL` — these always match what the server was started with.
2. Runs a **non-blocking** background health check at startup. Never delays
   the prompt.
3. Exposes `zdots_ai_infer PROMPT [SYSTEM]` — used by `ai`, `?`, and
   `history-analyze --ai`.

### `ai` — interactive shell function

Defined in `conf.d/72-ai-function.zsh`. **Requires an interactive zsh session.**

```sh
ai "What does SIGPIPE mean in a curl pipe"
git diff | ai "Write a commit message"
cat error.log | ai "Find root cause"
history-analyze --ai --limit 200
ai --help    # show runtime info, model, server status
```

Every `ai` call emits an OTel span to the local collector (service: `zdots-shell`).

If the server is down, `ai` fails fast:

```
ai: llama.cpp server not responding at http://127.0.0.1:11500
    Start it with: llama-ctl server start
```

### `ai-query` — subprocess-safe script

**The `ai` function is a zsh function. It cannot be called from bash
subprocesses, agent sandboxes, or any context without the interactive zsh
environment loaded.** This includes agent shells, scripts, CI, and
any non-interactive shell.

`bin/ai-query` is the solution — a plain bash script that calls the same HTTP
API and is accessible from any context:

```sh
# Same interface as `ai`
ai-query "What does SIGPIPE mean?"
git diff | ai-query "Write a commit message"
cat error.log | ai-query "Find the root cause"

# Extra options
ai-query --system "You are a JSON formatter" "pretty print this" < data.json
ai-query --model local --endpoint http://127.0.0.1:11500 "prompt"
ai-query --help
```

**Options:**

| Flag | Short | Description |
|---|---|---|
| `--system TEXT` | `-s` | Override system prompt |
| `--model NAME` | `-m` | Override model name (default: `local`) |
| `--endpoint URL` | `-e` | Override server URL |
| `--help` | `-h` | Show usage |

**Environment variables** (fall through from shell if set, otherwise defaults):

| Variable | Default | Description |
|---|---|---|
| `ZDOTS_AI_ENDPOINT` | `http://127.0.0.1:11500` | Server base URL |
| `ZDOTS_AI_MODEL` | `local` | Model name / alias |

`ai-query` does not emit OTel spans (no shell environment to read trace IDs from).
Use `llama-ctl server health` to check server state from a subprocess.

---

## Health Check

```sh
llama-ctl server health && echo "up" || echo "down"

# Raw endpoints
curl -sf http://127.0.0.1:11500/health
curl -sf http://127.0.0.1:11500/v1/models | jq '.data[0].id'

# Full server properties
curl -sf http://127.0.0.1:11500/props | jq '{total_slots, model_path}'

# Integration test (validates RubyLLM × llama.cpp end-to-end)
ruby tests/llama_integration.rb --quick   # 8 tests, ~15s
ruby tests/llama_integration.rb           # 14 tests, full suite
```

`zdots-ctl check` runs the quick integration test automatically as part of its
deep diagnostic.

---

## Update Path

```sh
brew upgrade llama.cpp    # update binary
llama-ctl server install  # regenerate plist with new binary path + restart
```

Or via the zdots upgrade alias if wired:

```sh
upgrade-ai   # brew upgrade + re-hydrate model if missing + prune stale GGUFs
```

---

## Configuration Reference

### Adjusting context size

```yaml
# etc/ai-models.yaml — per profile
profiles:
  standard:
    ctx_size: 65536   # double context; uses ~2x KV cache memory
```

### Adjusting generation cap

```yaml
server:
  n_predict: 4096   # raise for long code generation
  n_predict: -1     # remove cap entirely
```

### Adjusting KV cache memory

```yaml
server:
  cache_type_k: f16   # restore default (higher memory, no quality change)
  cache_type_v: f16
  # or go further:
  cache_type_k: q4_0  # experimental, reduces memory further
  cache_type_v: q4_0
```

### Disabling prefix cache reuse

```yaml
server:
  cache_reuse: 0
```

### Changing the API model alias

```yaml
server:
  alias: "gpt-3.5-turbo"   # for integrations that hard-code this name
  alias: ""                  # use the GGUF filename as the model ID
```

### Reducing memory pressure

```yaml
server:
  parallel: 1    # one slot instead of two; halves KV cache footprint
```

---

## Agent Notes

- **Calling AI from a subprocess/agent:** Do NOT use the `ai` zsh function —
  it requires an interactive zsh session. Use instead:
  - `ai-query <prompt>` — the subprocess-safe bash script in `bin/`
  - `curl` directly to `http://127.0.0.1:11500/v1/chat/completions`
  - `llama-ctl <command>` — the lifecycle script works from any bash context
- **Discovering server limits:** Run `llama-ctl server config --json` to get all
  resolved server parameters. Use `ubatch_size` as the maximum safe embedding
  input length. Use `alias` as the model name in API requests.
- **Binary not installed:** `llama-ctl server install` before any inference.
- **Model not downloaded:** `llama-ctl model-download` before the second `llama-ctl server install`.
- **Config changes:** `llama-ctl server install` is the only command needed — rewrites the plist and restarts the server.
- **Composition root:** `ZDOTS_SERVICE_AI=llama-cpp` in `.zdots.env`. Changing this switches the entire AI subsystem.
- **OOM:** Reduce `parallel: 1` or switch to `constrained` profile.
- **Default profile:** `default_profile` in yaml is authoritative when `ZDOTS_AI_PROFILE` is not exported.
- **Model name in API calls:** Always use `model: "local"` (the alias). Survives profile switches.
- **Log file:** `~/.local/state/zsh/llama-server.log`
- **Plist:** `~/Library/LaunchAgents/com.zdots.llama-server.plist`
- **Crash throttle:** launchd waits 10s between restarts (`ThrottleInterval: 10`).
