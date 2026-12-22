---
id: readme
title: "Zdots: The Deepened Shell Platform"
purpose: Primary entry point and system overview for the Zdots environment.
links:
  - id: architecture
    rel: child
  - id: setup
    rel: child
  - id: configuration
    rel: child
---

# Zdots: The Deepened Shell Platform

```bash
# Cold Start (Fresh macOS Machine):
git clone https://github.com/just3ws/zdots.git ~/.config/zsh && ~/.config/zsh/bin/bootstrap

# Selective / Pre-Configured Host:
git clone https://github.com/just3ws/zdots.git ~/.config/zsh
cp ~/.config/zsh/.zdots.local.example ~/.config/zsh/.zdots.local
# Edit ~/.config/zsh/.zdots.local to tune local overrides before running bin/bootstrap
```

> Local AI · Privacy-first · Native OTel → Jaeger v2 · Build-time D2 diagrams · Bats + Go test suites · Single-command restore

For detailed machine setup and selective installation options, see [SETUP.md](SETUP.md) and the [Bootstrap Playbook](docs/bootstrap-playbook.md).

---

Zdots is more than a Zsh configuration; it is a **Deepened Shell Platform** engineered for local AI development and systemic observability. While traditional dotfiles focus on visual aesthetics and aliases, Zdots provides a high-leverage **Control Plane** for local inference, distributed tracing, and declarative service management.

---

## 1. Core Architectural Pillars

Zdots is built on a "Deepened" architectural philosophy: a small number of semantic interfaces providing massive leverage.

| Pillar | Description | Implementation |
|---|---|---|
| **Local AI Runtime** | Local inference via **llama.cpp** and transcription via **whisper.cpp**. | `llama-ctl`, `whisper-ctl` |
| **Shell Brain** | Structured PostgreSQL storage for methodologies and lessons. | `zdots-ctx`, `ctx-mcp` |
| **System Observability** | Shell-command telemetry flows through OTel to bare-metal Jaeger v2 and rotated local JSONL files; suppression and redaction rules apply. | `conf.d/56-cmd-analytics.zsh`, `bin/otel-collector`, `bin/jaeger-ctl` |
| **Declarative Lifecycle** | Shared lifecycle primitives support service management; deeper orchestration is tracked in the Backlog. | `lib/lifecycle.bash`, Z-045, Z-047 |
| **Sentient Workbench** | Task-driven orchestration, trace propagation, and UX awareness. | `ztask`, `gemini-invoke` |
| **Semantic Config** | Centralized Registry resolves derived endpoints from YAML. | `lib/metadata.bash` |
| **Asset Management** | Unified store for downloading and caching AI model assets. | `lib/model-store.bash` |

---

## 2. Why it's "Deep"

Traditional shell configs are **shallow**: a bug in one service's management logic must be fixed everywhere. Zdots is **deep**:

1.  **Opaque Service Seams**: `zdots-ctl` coordinates services through their CLI grammar. A uniform Colima Docker/Compose adapter is still open work (Z-045), followed by orchestration deepening (Z-047).
2.  **Locality of Logic**: `launchd` plist generation, HuggingFace model downloads, and endpoint construction are concentrated in core libraries.
3.  **High-Signal Validation**: Includes a Bats suite and `secret-scan` to check platform integrity.

---

## 3. Local AI and Transcription

Zdots includes a production-grade local AI runtime out of the box:

*   **Inference**: llama.cpp. Active model profiles and server settings are defined in [`etc/ai-models.yaml`](etc/ai-models.yaml); see [docs/llama-cpp.md](docs/llama-cpp.md).
*   **Model architecture and inventory**: [Local Model Architecture and Implementation](docs/local-model-architecture.md) documents caller paths, runtime ownership, exact model metadata, and the dated file audit.
*   **Transcription**: whisper.cpp for local audio-to-text; see the transcription tooling in [docs/tooling.md](docs/tooling.md).
*   **Guardrails**: `ai-query` applies the configured security and input-normalization path.
*   **Workflows**: Audio and media workflows are documented in [docs/ingest-media-pipeline.md](docs/ingest-media-pipeline.md).

Panoramic View is the permanent cartography for instrumented workflow runs,
including normal operations and its synthetic control tracer. It preserves
work-item journeys, per-execution identity, asynchronous correlation, route and
offramp outcomes, and latency between checkpoints. See the
[Panoramic View agent guidance](.agents/skills/panoramic-view/SKILL.md), the
[Panoramic CLI documentation](docs/tooling.md), and the centralized open
contracts and multi-language SDKs at
[Panoramic View Labs](https://panoramicviewlabs.github.io/)
([`github.com/panoramicviewlabs/spec`](https://github.com/panoramicviewlabs/spec)).

```bash
mp panoramic runs 20
mp panoramic calibrate media-publication --flow media-publication.v1 --class operational
```

---

## 4. Architecture Diagrams

- **Applies to version:** `0909026.M3`
- **Last verified:** `2026-11-28`
- **Reconfirm by:** `2027-02-26`

Build-time D2/Graphviz SVGs (compiled with `zdots-diagrams build` and drift-checked via `zdots-diagrams check`) are indexed in [docs/diagrams/README.md](docs/diagrams/README.md). For the interactive cross-project LAN map, port inventory, and live service signals, see the [System Atlas](docs/system-atlas.md).

![Panoramic View Labs and zdots Root Platform](docs/diagrams/svg/platform-ecosystem.svg)

![zdots Platform Service Plane and Native Observability](docs/diagrams/svg/service-plane-and-observability.svg)

### System Overview
The Zdots platform operates as a "Sidecar Control Plane" on the host. All services run natively — no Docker or Colima dependency in the observability path (Z-134).

```mermaid
architecture-beta
    group host(logos:apple)[Bare Metal macOS]

    service zsh(logos:zsh-icon)[Zsh Shell] in host
    service collector(logos:opentelemetry)[OTel Collector] in host
    service brain(logos:postgresql)[Postgres Brain] in host
    service ai(logos:meta)[llama cpp 11500 Inference] in host
    service embed(logos:meta)[llama cpp embedding profile] in host
    service cache(logos:redis)[Redis] in host

    service jaeger(logos:opentelemetry)[Jaeger v2] in host

    zsh:R -- L:collector
    collector:B -- T:jaeger
    zsh:B -- T:brain
    zsh:L -- R:ai
    brain:R -- L:ai
    zsh:T -- B:cache
    brain:L -- R:embed
```

### Telemetry Signal Flow
Data is captured synchronously by the shell and asynchronously exported/persisted by the collector.

```mermaid
sequenceDiagram
    participant Shell as Zsh Shell
    participant Collector as OTel Collector (Host)
    participant Jaeger as Jaeger v2 (Host, native)
    participant Disk as Local Storage

    Note over Shell: Command Executed
    Shell->>Collector: OTLP Trace Span (HTTP:4318)
    
    par Parallel Export
        Collector->>Disk: Write rotated traces/logs/metrics JSONL
        Collector->>Jaeger: Forward traces via OTLP gRPC (:14317)
    end

    Note over Jaeger: Traces Indexed
    Jaeger->>Jaeger: Serve Trace UI (:16686)
```

### Shared Service Lifecycle
Shared lifecycle helpers (`lib/lifecycle.bash`) provide common primitives alongside `libexec/zdots-core`.

```mermaid
graph LR
    subgraph ControlPlane ["zdots-ctl (Orchestrator)"]
        A[llama-ctl]
        B[otel-collector]
        C[jaeger-ctl]
    end

    subgraph LifecycleEngine ["lib/svc-launchd.bash"]
        L1[launchd primitives]
        L3[Status/Health Formatters]
    end

    A -- "delegates" --> L1
    A -- "delegates" --> L3
    
    B -- "delegates" --> L1
    B -- "delegates" --> L3
    
    C -- "delegates" --> L1
    C -- "delegates" --> L3

    L3 -- "Standard Output" --> UI[Terminal / JSON]
```

---

## 5. Operational Commands

All components are standalone executables in `bin/`. Full tool reference: [docs/tooling.md](docs/tooling.md).

| Command | Purpose |
|---|---|
| `zdots-ctl` | Platform orchestrator: `up/down/reset/install/check/status` |
| `zdots-ctx` | Knowledge layer CLI: `query/capture/hydrate/sync-history/backup/seed` |
| `ztask` | Task orchestrator: `start/done/stop/status <id>` — hydrates env to a task |
| `zdots-ask` | Domain-aware AI router (shell/ruby/phi/default) |
| `zdots-quiz` | Local model capability probe: `--quick` (3 cases) or full (14 cases) |
| `zdots-keychain` | Secrets management: `add/get/list` — stores to macOS Keychain |
| `zdots-status` | Self-refreshing service + env + storage status panel |
| `zmorning` | Daily context brief + optional Pi orientation |
| `zdash` | fzf task picker wired to Pi↔Aider↔ztask cycle |
| `agent-guide` | Live endpoint + capability map for agent sessions |
| `zdots-log-analyze` | Package bootstrap/update/upgrade logs for Pi, `ai-query`, or human diagnostics |
| `bench` | Shell startup benchmark; guards 350ms performance budget |
| `gemini-invoke` | Observable Gemini bridge (aliased to `gm`) |
| `llama-ctl` | Local LLM lifecycle, profiles, and hardware tuning |
| `whisper-ctl` | Local transcription engine and model management |
| `ai-query` | Guarded LLM inference with PHI scrubbing |
| `otel-collector` | Bare-metal OTel collector and tracing pipeline |
| `jaeger-ctl` | Native Jaeger v2 trace storage & UI (`zsvc jaeger`) |
| `zdots-diagrams` | Build-time D2/Graphviz SVG compiler and drift checker (`build` / `check`) |
| `secret-scan` | High-confidence credential leak detection |
| `zdots-issue` | Agent help desk: file a bug, question, or capability request |

---

## 6. High-Value Superpowers

### Sentient Workbench
The shell is your prompt interface, providing deep context and task-driven orchestration.

*   **Collaborative Hand-off**: Every agent session (via `gm`) is linked to the shell trace.
*   **Task Hydration**: `ztask start <id>` morphs the environment to match your intent.

### Autonomous Shell Brain (`zdots-ctx`)
Your shell learns as you work, distilling complex sessions into structured knowledge.

```bash
zdots-ctx capture
```

*   **Semantic Memory**: Uses local AI to distill "Intent vs Result" from your OTel traces and history.
*   **Methodology Store**: A permanent PostgreSQL brain for your architectural standards.
*   **AI Bridge (MCP)**: Exposes your brain to AI agents via the Model Context Protocol (`ctx-mcp`) — agents can query standards and contribute new lessons.
*   **Full-Text Search**: Sub-second lookups over your entire history of technical lessons.

### Deploy Diagnostics Without OTel
Bootstrap, update, and upgrade runs emit phase-marked logs and summaries under `~/.local/state/zsh`.
Use `zdots-log-analyze` when the remote host is constrained or the OTel stack is down:

```bash
zdots-log-analyze update --tail 160
zdots-log-analyze bootstrap --ai
zdots-ctx diagnose-log upgrade
```

The helper includes local system context, Brewfile selection, tool availability, and AI endpoint health before asking the model to diagnose the run.

### Side-Effect Broker (Job Queue)
Manage high-cost operations (like batch media transcription) securely via PostgreSQL.

```bash
zdots-ctx enqueue transcription '{"url": "https://youtu.be/..."}'
zdots-ctx worker --type transcription
```

*   **Idempotency**: Prevents duplicate jobs by hashing payload and type.
*   **WIP Limits & Concurrency**: Workers process jobs sequentially to protect machine resources (e.g., VRAM, CPU).
*   **Resilience & Backoff**: Exponential backoff for temporary failures and a Dead-Letter Queue (DLQ) for permanent failures.
*   **Observability**: Real-time queue depth exported to the local OpenTelemetry stack (`zdots-ctx metrics-loop`).

### YouTube Transcription (`ztranscribe`)
A high-performance pipeline for deep context extraction from YouTube videos.

```bash
ztranscribe 'https://www.youtube.com/watch?v=...' --diarize
```

*   **Max Quality**: Extracts best audio (`yt-dlp`) → 16kHz Mono (`ffmpeg`) → `large-v3` (`whisper.cpp`).
*   **Multi-Context**: Generates `.txt`, `.json`, `.srt`, `.vtt`, and `.csv` transcripts simultaneously.
*   **Diarization**: Optional `--diarize` flag identifies "who said what" via `pyannote.audio`.
*   **Hygiene**: Automatically discards heavy media files after processing (override with `--keep-media`).
*   **Metadata**: Captures full video metadata in `.info.json` for RAG and archival.

---

## 7. Local AI Routing Layer

Zdots routes every prompt through a domain-aware local LLM layer before any frontier model is considered. The 7B model runs entirely on-device — no cloud egress, no API keys required for covered tasks.

```mermaid
flowchart LR
    subgraph Router["AI Router Layer"]
        direction TB
        ask["<b>zdots-ask</b>\ndomain router"]
        prompts["<b>etc/prompts/</b>\nzdots-{default,shell,ruby,phi}.md"]
        aiquery["<b>ai-query</b>\nguardrail wrapper"]
        boundary["<b>ai_boundary.bash</b>\nPHI gate · endpoint lock"]
        ask -->|selects| prompts
        ask -->|calls| aiquery
        aiquery -->|enforces| boundary
    end

    subgraph Inference["Local Inference (loopback only)"]
        llama["<b>llama.cpp :11500</b><br/>Qwen3-8B Q4_K_M<br/>32k ctx · Metal GPU"]
    end

    subgraph Ops["Verification"]
        ctl["zdots-ctl check"]
        quiz["zdots-quiz\n14-case probe"]
        quiz -->|calls| ask
        ctl -->|inspects| ask
    end

    boundary -->|127.0.0.1:11500 only| llama
```

**Domain routing** — prompt keywords determine which system prompt is injected:

| Domain | Trigger keywords | Covers |
|---|---|---|
| `shell` | zsh · zle · widget · conf.d · zdots-ctl | ZLE widgets, check helpers, AI call pattern, OTel spans |
| `ruby` | sequel · migration · .rb · zdots_rw | Sequel migrations, pgcrypto accessors, PHI columns |
| `phi` | privacy · redaction · encryption · posture | Multi-layer sensitive-data defense & posture verification |
| `default` | *(fallback)* | DB roles, tool names, capture constraints |

All prompts use the **Caveman Voice**: technical precision, zero filler, code first.

```bash
zdots-ask "write ZLE widget that saves BUFFER and opens fzf"   # auto-detects shell
zdots-ask --domain ruby "add nullable column to lessons table"  # explicit domain
zdots-ask --dry-run "is this PHI-safe?"                        # inspect routing
zdots-quiz --quick                                              # 3-case smoke test
```

→ Full documentation: [docs/local-ai.md](docs/local-ai.md)

---

## 8. Setup & Documentation

Refer to [SETUP.md](SETUP.md) for the full clone-to-running walkthrough.

```sh
make bootstrap          # Full platform installation & model hydration
zdots-ctl status        # Confirm entire stack is green
```

*   [docs/diagrams/README.md](docs/diagrams/README.md) — **Build-Time D2 Architecture Diagrams** (`zdots-diagrams build` / `check`).
*   [docs/system-atlas.md](docs/system-atlas.md) — **System Atlas** — interactive topology map and live service signals.
*   [docs/bootstrap-playbook.md](docs/bootstrap-playbook.md) — **Fresh Machine Bootstrap & AI Agent Orchestration Playbook**.
*   [docs/lifecycle.md](docs/lifecycle.md) — **Project lifecycle, setup, and tutorial**.
*   [docs/TUTORIAL_ZDOTS_ONBOARDING.md](docs/TUTORIAL_ZDOTS_ONBOARDING.md) — End-to-end onboarding, capability map, and core workflows.
*   [docs/TUTORIAL_GITHUB_SSH_KEYS.md](docs/TUTORIAL_GITHUB_SSH_KEYS.md) — Explicit GitHub SSH setup and rotation across accounts.
*   [docs/architecture.md](docs/architecture.md) — The DI pattern and loading sequence.
*   [docs/platform-service-plane.md](docs/platform-service-plane.md) — Service lifecycles, E2E coverage, and stability isolation.
*   [docs/architecture-diagram-audit-plan.md](docs/architecture-diagram-audit-plan.md) — Diagram audit plan for reasoning about the repo from many perspectives.
*   [docs/repository-evolution.md](docs/repository-evolution.md) — Git-derived timelines, histograms, velocity charts, and branch-flow diagrams.
*   [docs/local-ai.md](docs/local-ai.md) — Local AI routing layer: architecture, prompts, capability map, quiz.
*   [docs/tooling.md](docs/tooling.md) — Key tools reference: what to reach for and why (organized by workflow).
*   [SETUP.md](SETUP.md) — Clone-to-running on a fresh machine, privacy checklist, and selective host setup.
*   [docs/testing.md](docs/testing.md) — How we ensure the build is always green.
*   [AGENTS.md](AGENTS.md) — Orientation for all agents, including RTK rules.
