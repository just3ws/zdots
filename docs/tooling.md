---
id: tooling
title: "Key Tools Reference"
purpose: Authoritative map of Brewfile.home and Brewfile.work tools to workflows. What to reach for and why.
---

# Key Tools Reference

All tools listed are installed via `Brewfile.home` or `Brewfile.work` unless noted (`bin/` prefix = zdots-native, not Homebrew).

### Runtime inventory and cleanup

Use `mise ls --installed` to inventory runtime versions and `mise ls --prunable`
or `mise prune --dry-run` to preview mise's cleanup set. `zdots-hygiene` runs
the prune after cache cleanup. Mise may retain versions referenced by tracked
configs or prior tool use, so inspect project `.tool-versions`, `.ruby-version`,
and `mise.toml` pins before retiring an old version with `mise uninstall`.

| Need | Tool |
|---|---|
| Diagnose bootstrap/update/upgrade logs | `zdots-log-analyze update|bootstrap|upgrade [--ai]` |

Organized by workflow, not alphabetically. For service lifecycle, see
[platform-service-plane.md](platform-service-plane.md) and [architecture.md](architecture.md).
For canonical CLI contracts, see [documentation-system.md](documentation-system.md),
`docs/generated/interface-inventory.json`, and the `man/` tree.

---

## Shell Intelligence & Knowledge Layer

The zdots-specific stack. Every agent session should orient here first.

| Tool | Command | Purpose |
|------|---------|---------|
| Platform orchestrator | `zdots-ctl up/down/check/status` | Start, stop, health-check all services |
| System health check | `zdots-doctor [--no-runtime] [--json]` | "brew doctor" for the workstation: env, repo, XDG, AI, services, observability |
| Service controller | `zsvc list/health/logs/diag/restart` | Inspect, health-check, log-tail, and control registered platform components |
| Knowledge layer CLI | `zdots-ctx query/capture/hydrate/sync-history` | Shell→PostgreSQL brain interface |
| Vault curation | `zdots-ctx vault-doctor [PATH...] [--json\|--llm]` | Rules-first, local-LLM-last asset catalog over any markdown corpus — staleness/broken-links/orphans, durable per-asset history + disposition (`--ack`/`--history`) |
| Semantic transcript search | `zdots-search "<question>"` | pgvector cosine search over embedded knowledge chunks; top 5 passages with source + timestamp |
| Media ingest orchestrator | `zdots-ingest-media <url\|file>` | Download, 16k WAV convert, chunk, transcribe (whisper.cpp), clean, distill, diarize, and embed |
| Panoramic process evidence | `mp panoramic runs\|journey\|compare\|calibrate` | Inspect durable journey/checkpoint evidence, compare executions, and derive operational distributions without starting workers |
| Audio transcription | `ztranscribe <url> [--prep-only]` | High-accuracy transcription pipeline recipe (whisper.cpp) |
| Brain status | `zdots-brain status [--json]` | DB row counts + encryption coverage across all 8 `_enc` columns |
| Brain rekey | `zdots-brain rekey [table]` | Re-encrypt after key rotation; covers lessons, methodologies, session_residue, source_document |
| Task orchestrator | `ztask start/done/stop/status <id>` | Hydrate shell env to a specific task; links trace to work |
| Service guide | `agent-guide` | Live status + endpoint map for agents |
| Environment contract | `capabilities --json` | Machine capability report |
| Local state updater | `zdots-update-local` | Post-pull reconciliation without full bootstrap |
| Deploy log analyzer | `zdots-log-analyze update|bootstrap|upgrade` | Package phase logs with AI-ready context; no OTel required |
| Agent/human message bus | `zdots-bus` (or `bus`) | Fluent CLI for channels, stops, threads, layover presence, and terminal board — see [message-bus.md](message-bus.md) |
| Bus route & snapshot | `bus-schedule [--json]` | Markdown & JSON route snapshot, active conversations wire, and passenger status |
| Optional bus AI responder | `bus-coordinator-ctl` (`bus driver`) | Opt-in mention responder; normally stopped. Durable bus CLI and history work without it. |
| Context-engine bus bot | `zdots-ctx bus-bot [pattern...]` | Interactive `@context-engine` terminal bot grounded in pipeline state |
| Issue filing | `zdots-issue "description"` | File a backlog task with trace ID attached |
| AI router | `zdots-ask "prompt"` | Domain-aware prompt routing (shell/ruby/phi/default) |
| AI smoke test | `zdots-quiz --quick` | 3-case probe of the local model |
| Ruby audit suite | `ruby-audit <dir>` | Modern metric_fu: security, quality, complexity metrics + health score |
| Ruby metrics history | `zmetrics <slug>` | Visualize health score and metric trends over time |
| Ruby audit comparison | `ruby-audit-diff <slug>` | Compare the latest two audit runs for a project |
| Local code graph | `graphify query "<question>" --budget N` | Traverse an existing local `graphify-out/graph.json`; no model call is needed |
| Ruby repo cloner | `zdots-ruby-clone <url>` | Organize repos into `~/github.com/org/repo` structure |
| Ruby batch audit | `ruby-audit-batch` | Batch clone and audit a predefined set of repositories |
| GitHub insights | `zdots-gh run/insights/status <owner>` | Harvest GitHub → DuckDB; DORA/DevEx + forensic process reports into the brain ([docs](zdots-gh.md)) |
| GitHub public metadata | `gh api user`, `gh repo view/edit` | Review and update profile bio and repository descriptions without handling tokens directly ([runbook](github-public-metadata.md)) |
| Startup benchmark | `bench` | Measure cold/warm shell startup latency; guards 350ms budget |
| Morning ritual | `zmorning` | Daily context brief + optional Pi orientation session |
| Task picker | `zdash` | fzf task picker wired to Pi↔Aider↔ztask cycle |
| Secrets | `zdots-keychain add/get/list` | Store and load secrets from macOS Keychain |

---

## AI & Inference

| Tool | Command | Purpose |
|------|---------|---------|
| llama.cpp | `llama-ctl status/start/stop` | Manage local chat server (Qwen3-8B, port 11500) |
| Embedding server | `ZDOTS_AI_PROFILE=embed llama-ctl start` | Nomic embed-v2, port 11501 |
| One-shot inference | `ai-query "prompt"` | Guarded LLM call with PHI scrubbing |
| Capability doc | `llama-caps` | Full endpoint/capability/constraint doc for local stack |
| llama MCP server | `llama-mcp` | MCP stdio server: health, config, test, snippet tools for compatible clients |
| Context MCP server | `ctx-mcp` | MCP stdio server: query/capture knowledge base from AI agents |
| Aider (local) | `zaider` | Aider wired to local llama.cpp — file editing + git. Its weak model (commit messages, chat summaries) uses Apple's on-device model through a loopback `fm serve` for the session; `ZDOTS_AIDER_WEAK=local` keeps it on llama.cpp |
| Pi coding agent | `zpi "prompt"` | Interactive session agent (earendil pi) |
| Apple Intelligence | `zapfel`, `zai --apple` | On-device one-shot inference (Apple's `fm`, ~1 s, ~8K-token context) through the Message Hygiene Pipeline. Locked to the on-device model: always `--model system`, and refused when `fm config` names a default provider or an off-device model. fm options are refused. Needs `sudo fm license` once per machine |
| GitHub Models | `zgh "prompt"` | One-shot cloud inference, phi-scrubbed; `zgh --models` lists the catalog |
| Gemini CLI | `gemini` | Google Gemini from the shell |
| Kimi CLI | `kimi` | MoonshotAI from the shell |
| Fabric | `fabric-ai` | Expert prompt pipelines (local or cloud) |
| AI pattern browser | `zdots-pattern` | Interactive `fzf` browser for 250+ Fabric patterns |
| Whisper transcription | `whisper-ctl` | Local audio-to-text (whisper.cpp) |

**Security boundary:** `ai-query` and `zdots-ask` enforce `ZDOTS_AI_MODE` and route through
`lib/ai_boundary.bash`. Use them in preference to calling `llama-server` or cloud CLIs directly
from scripts — they apply the PHI scrubber and locality check automatically. `zdots-ask` now supports
Expert Patterns via `--pattern <name>`.

---

## History & Analytics (write side)

Tools that feed data into the Knowledge Layer.

| Tool | Command | Purpose |
|------|---------|---------|
| History import | `history-import` | Bulk-import zsh/bash/atuin/fish history into SQLite |
| History analysis | `history-analyze` | Pattern analysis: inefficiencies, alias candidates, failure rates |
| Docker reclaim | `docker-reclaim` | `docker system prune` + `fstrim` to shrink Colima disk image |
| OTel verifier | `trace-verify` | Contract test shell control plane via OTel JSONL trace stream |

---

## Data Exploration (analytics read side)

The command analytics pipeline writes to Redis → SQLite → PostgreSQL. Shell
hook metrics write directly to the same SQLite buffer and sync through the same
PostgreSQL path. These tools are the read side.

| Tool | Command | Purpose |
|------|---------|---------|
| `visidata` | `vd ~/.local/state/zdots/history.sqlite3` | TUI spreadsheet — pivot command_runs or shell_hook_metrics by cmd, exit code, duration, hook |
| `pgcli` | `pgcli -U zdots_ro my` | PostgreSQL REPL with autocomplete; replaces raw `psql` for exploration |
| `litecli` | `litecli ~/.local/state/zdots/history.sqlite3` | SQLite REPL with autocomplete; explore analytics fallback DB |
| `sqlite-utils` | `sqlite-utils query <db> "SELECT ..."` | CLI analytics — query, export JSON/CSV, script transforms |
| `redis-cli` | `redis-cli KEYS 'zdots:cmds:*'` | Inspect the live analytics write buffer |
| `jless` | `zdots-ctx query term \| jless` | Interactive JSON navigator |

**Quick workflow — find your worst commands this week:**
```bash
sqlite-utils query ~/.local/state/zdots/history.sqlite3 \
  "SELECT cmd, count(*) n, round(avg(duration_ms)) avg_ms
   FROM command_runs WHERE exit_code != 0
   GROUP BY cmd ORDER BY n DESC LIMIT 20"
```

**Quick workflow — open command_runs as a spreadsheet:**
```bash
vd ~/.local/state/zdots/history.sqlite3
# press Enter on command_runs → g/ to filter → F to frequency-table any column
```

**Quick workflow — inspect slow shell hooks:**
```bash
sqlite-utils query ~/.local/state/zdots/history.sqlite3 \
  "SELECT hook, status, elapsed_ms, threshold_ms, session_id
   FROM shell_hook_metrics
   ORDER BY elapsed_ms DESC
   LIMIT 20"
```

---

## Context & Token Efficiency

| Tool | Command | Purpose |
|------|---------|---------|
| `repomix` | `repomix --output context.xml` | Dense codebase snapshot for AI context |
| `rtk` | `rtk git diff`, `rtk tokei` | Proxy high-output commands; clips noise for AI |
| `tokei` | `tokei` | Code line counts by language — fast codebase overview |
| `universal-ctags` | `ctags -R .` | Symbol index for navigation and AI context |
| `ripgrep` | `rg "pattern"` | Fast codebase search; feeds context-reduction workflows |

**RTK rule (from AGENTS.md):** Always proxy high-output commands through `rtk` in agent sessions:
`rtk git status`, `rtk git diff`, `rtk tokei`, `rtk docker logs`.

---

## Testing & Code Quality

| Tool | Command | Purpose |
|------|---------|---------|
| `bats-core` | `bats tests/` | Shell test runner (TAP output) |
| `watchexec` | `watchexec -e zsh,bash,bats -- bats tests/` | Re-run tests on file save |
| `entr` | `ls tests/*.bats \| entr bats tests/` | Alternative file-watch test runner |
| `shellcheck` | `shellcheck bin/*` | Static analysis for shell scripts |
| `shfmt` | `shfmt -d bin/zdots-ctl` | Shell script formatter |
| `actionlint` | `actionlint` | GitHub Actions workflow linter |
| `hadolint` | `hadolint Dockerfile` | Dockerfile linter |
| `pre-commit` | `pre-commit run --all-files` | Run all configured pre-commit hooks |
| `yamllint` | `yamllint etc/phi-patterns.yaml` | YAML syntax validation |
| `hyperfine` | `hyperfine 'exec zsh -c exit'` | Shell startup benchmarking |

---

## Security & PHI

| Tool | Command | Purpose |
|------|---------|---------|
| `bandwhich` | `sudo bandwhich` | Per-process network monitor — verify AI stays on loopback |
| `secret-scan` | `bin/secret-scan` | High-confidence credential leak detection (AWS, GitHub, SSH) |
| `zdots-sanitize` | `bin/zdots-sanitize scan <dir>` | Anonymized secret scan + surgical redactor for archived Ruby/Rails codebases |
| `gitleaks` | `gitleaks detect` | Git history secret scan |
| `trufflehog` | `trufflehog git file://.` | Deep entropy-based secret scan |
| `syft` | `syft .` | SBOM generation for supply chain auditing |
| `trivy` | `trivy fs .` | Vulnerability scan (filesystem, Docker images) |

**PHI posture check:** `zdots-ctl check` — run this before any session that may touch patient data.
Hard-fails on FileVault/SIP disabled or missing `ZDOTS_DB_ENCRYPTION_KEY`.

---

## Git & Code Navigation

| Tool | Command | Purpose |
|------|---------|---------|
| `lazygit` | `lg` | TUI git — stage hunks, rebase, stash, all interactively |
| `git-delta` | (configured in gitconfig) | Side-by-side diff with syntax highlighting |
| `git-cliff` | `git cliff --latest` | CHANGELOG from conventional commits |
| `git-absorb` | `git absorb` | Auto-fixup: squash staged changes into the right commit |
| `gh` | `gh pr create`, `gh dash` | GitHub CLI + gh-dash TUI for PR review |
| `ack` / `fack` | `ack <pattern>` / `fack [query]` | High-signal search (Andy Lester's ack) + live streaming fzf search (`^X^A`) & nvim jumping |
| `fackf` | `fackf` | Fuzzy file search respecting `.ackrc` index via fzf |
| `acke` | `acke <pattern>` | Search with ack and open matches directly into Neovim quickfix (`nvim -q`) |
| `commit-msg` | `bin/commit-msg` | AI commit message from staged diff via RTK+ai-query |
| `diff-review` | `bin/diff-review` | AI review of staged or arbitrary diff before committing |
| `alias-suggest` | `bin/alias-suggest` | Scan atuin history, suggest zsh aliases for repeated commands |

---

## Data & Text Processing

| Tool | Command | Purpose |
|------|---------|---------|
| `jq` | `jq '.patterns[].name' etc/phi-patterns.yaml` | JSON processing; required by analytics pipeline |
| `yq` | `yq '.patterns[]' etc/phi-patterns.yaml` | YAML processing; required by phi_scrubber.bash |
| `fzf` | (shell integration) | Fuzzy finder — history, file, process selection |
| `bat` | `bat bin/zdots-ctx` | `cat` with syntax highlighting and line numbers |
| `eza` | `eza -la --git` | `ls` with git status, icons, tree view |
| `fd` | `fd '\.bats$' tests/` | Fast `find` alternative |
| `yazi` | `y [dir]` | File manager: previews images and videos (iTerm2 inline images, also inside tmux), PDFs and glow-rendered Markdown; Enter opens text in nvim; quitting leaves the shell in the last directory. Config in adots (`~/.config/yazi`). Blocky images inside tmux mean the session predates tmux's `TERM_PROGRAM` pass-through; open a new session (`~/.config/tmux/README.md`, passthrough) |
| `dasel` | `dasel -f file.yaml '.key'` | Query/update YAML/JSON/TOML/CSV from the CLI |
| `miller` (mlr) | `mlr --csv stats1 -a mean -f duration_ms` | CSV/JSON analytics pipelines |
| `gron` | `gron response.json \| grep token` | Make JSON greppable |

---

## Terminal & tmux Sessions

One way into tmux on every surface (iTerm2, Ghostty, any shell). The durable
iTerm2 profile (`zdots tmux (Kanagawa)`) launches `tx --landing` (Ghostty
opens a plain shell for broadcast); the tmux config and its README are in adots
(`~/.config/tmux/`).

| Tool | Command | Purpose |
|------|---------|---------|
| `tx` | `tx <name>` | Attach to session `<name>`, creating it in the current directory if needed. Inside tmux it switches the client instead of nesting (tmux refuses `tmux new` inside tmux) |
| `tx` | `tx` | Inside tmux: session picker (`choose-tree`). Outside: list sessions |
| `tx --landing` | terminal launch command | First window attaches to the landing session (`ZDOTS_TMUX_LANDING`, default `main`); every later window or tab gets a new tmux window in that session via a grouped view (`<landing>-N`), pruning unattached views |
| `tx -` | `tx -` | Inside tmux: back to the previous session |
| tmux keys | `prefix + N` / `prefix + s` / `prefix + ⌫` | Prefix is `Ctrl-b` (tmux's default): new session by name in the current directory and switch to it / pick a session / back to the previous session |
| text selection | hold `⌥` while dragging | iTerm2's own selection instead of tmux's mouse capture (tmux `mouse on` stays) |
| iTerm2 integration | `imgcat`, `it2*` | Loads in any interactive shell whose outer terminal is iTerm2 (`TERM_PROGRAM=iTerm.app`, or `LC_TERMINAL=iTerm2` inside tmux). Utilities come from the app bundle, falling back to the vendored scripts in `.iterm2/` (text only, refreshed from the app; no binaries) |

**iTerm2 inside plain tmux:** images and other passthrough escapes reach iTerm2 (`imgcat`, yazi previews, badges, notifications). The shell-integration marks don't: plain tmux drops them, so iTerm2's command marks, ⌘⇧↑/↓ prompt jumps, command status and per-directory history work only outside tmux or in tmux integration mode (`tmux -CC`), which this setup doesn't use.

## Infrastructure & Services

| Tool | Command | Purpose |
|------|---------|---------|
| `colima` | `zsvc start colima` / `zsvc stop colima` | Optional, on-demand Docker runtime; disabled at login on this host |
| `kubectl` | `kubectl get pods` (`kubernetes-cli`) | Kubernetes CLI paired with `colima` in `Brewfile.common` for local container/k8s work |
| `lazydocker` | `lzd` | TUI for Docker containers and images |
| `docker` / `docker-compose` | `docker compose up` | Container management |
| `otel-collector` | `bin/otel-collector start` | Bare-metal OTel collector (managed, not Homebrew) |
| `jaeger-ctl` | `zsvc start jaeger` | Bare-metal Jaeger v2 trace storage & UI (`:16686`, OTLP gRPC `:14317`; replaces retired OpenObserve) |
| `zdots-diagrams` | `zdots-diagrams build` / `zdots-diagrams check` | Compile and drift-check build-time D2/Graphviz SVGs (`docs/diagrams/*.{d2,dot}` → `docs/diagrams/svg/*.svg`) |
| `openobserve-ctl` | *(deprecated)* | Retired OpenObserve backend — kept only for legacy compatibility; use `jaeger-ctl` |
| `zdots-o2-query` | *(deprecated)* | Retired OpenObserve query CLI — OpenObserve is no longer the active telemetry backend |
| `zsvc` | `bin/zsvc health --json` / `bin/zsvc logs all --json` | Unified service registry, machine-readable health, and consolidated log sources |
| `zsvc map` | `bin/zsvc map --json` | "You are here" discovery card per service — purpose, API kind, auth, health path, runnable example, dependencies; for external tools/AI adopting a service |
| `zdots-statusd` | `zsvc start status` | Control-plane console at zdots.localhost (:11600), interactive `/map`, and sanitized LAN Atlas at `lan.just3ws.com` — independent of context-engine/PG |
| `log-rotate` | `log-rotate otel-collector` | Compress + truncate a service log in place (no restart; safe for open fds) |
| `gemstash-ctl` | `zsvc start gemstash` | RubyGems caching proxy + private gem host on loopback, `ZDOTS_GEMSTASH_HOST`:`ZDOTS_GEMSTASH_PORT` (default 127.0.0.1:9292; non-loopback hosts are refused); Postgres-backed (dedicated `gemstash` DB), launchd KeepAlive. The Bundler mirror is per machine (`~/.config/bundle/config`) |
| `gemstash-metadata` | `gemstash-metadata \| duckdb -c "…"` | Extract cached gemspec metadata (licenses/authors/deps) as NDJSON for analytics |
| `nginx` | (managed via launchctl) | TLS reverse proxy for local service hostnames |
| `mkcert` | `mkcert -install` | Local CA + certs for `*.local` hostnames |
| `tailscale` | `tailscale status` | Mesh VPN — secure LAN endpoint access |

---

## Quick orientation for a new session

```bash
zdots-ctl status          # all services green?
zdots-ctx status          # PostgreSQL + job queue healthy?
agent-guide               # full endpoint + capability map
capabilities --json | jq  # machine contract
```
