---
name: zdots-core-instructions
scope: zdots repository
audience: all coding agents
canonical: true
---

# AGENTS.md — Core Context for AI Agents

Zdots is a modular, high-performance Zsh configuration ("Observable Control Plane").

<!-- CURRENT FOCUS — 2026-11-28 UTC
     Exact task status: Git + Backlog. Session details:
     ~/.config/adots/handoffs/2026-11-28-3.md (local-only). Update before close.

  Platform baseline: Astronomicon epoch 0893026.M3 is stamped across the
  versioned surfaces (zdots, adots, vdots, ztranscribe, media-pipeline,
  just3ws.github.io). ADR-0004 decoupled `my` as an optional private vault
  (`my.structure.v1`), and ADR-0005 consolidated core binaries under
  `libexec/zdots-core` with the `zdots.surface.v1` contract.

  Observability & lifecycle: Bare-metal Jaeger v2 (`jaeger-ctl`, `zsvc jaeger`,
  `:16686`, OTLP gRPC `:14317`) is the active tracing backend alongside rotated
  local JSONL telemetry. OpenObserve (`o2`) has been completely purged from host
  logs, binaries, `zdots-core`, docs, and tests. `zdots-ctl up/down`, `zsvc health`,
  and docs now target Jaeger v2. Colima is on-demand only and treated as pass
  when stopped in both `zdots-ctl check` and `zdots-doctor`.

  Docs-as-code & diagrams: Synthesized the converged downstream standard from
  phalanxduel, just3ws.github.io, and media-pipeline (`d2 --layout=elk
  --theme=0 --dark-theme=200 --pad=24`, Graphviz DOT, Typst, Pandoc, Z3, Marp).
  `Brewfile.common` declares `d2`, `typst`, `marp-cli`, and `z3`; `capabilities
  --json` probes `docs_as_code`; `bin/zdots-diagrams` compiles and drift-checks
  `docs/diagrams/*.d2` -> `docs/diagrams/svg/*.svg` (`tests/d2_diagrams.bats`).

  Recent platform milestones: host-aware safe-mode `upgrade` defaults
  (`c444066a`), Platform Constitution & local contract checks in `zdots-doctor`,
  Kanagawa Wave/Lotus dynamic appearance, Ruby 4.0.10, and local model
  architecture docs (`docs/local-model-architecture.md`).

  Open threads: Z-356 (/etc/hosts cleanup of retired grafana.local/lgtm.local,
  blocked on sudo), Z-373 (curate Groma scan), Z-374 (upgrade Homebrew failure
  masking). Disk space is tight (~17 GiB free vs 45 GiB reserve threshold).
  Keep local adots ghostty tweaks and my's private vault untouched.
-->



---

## Operating Discipline

- **Check before changing.** Identify current state, callers, ownership, and
  recovery path before touching a shared seam. Prefer a dry run and exact-path
  review. Never stage a diff you have not inspected.
- **Smallest safe change.** Follow existing structure; prefer deletion and
  standard-library solutions. Avoid speculative configuration or abstractions.
- **Slow down at irreversible boundaries.** PHI, credentials, public history,
  shared contracts, and force-pushes require a verified recovery path and
  explicit operator direction.
- **Prove important claims.** Use a check that can fail before a fix, then
  confirm it passes after. Do not describe an unrun check as verified.
- **Stop when the work is complete.** Review the diff, record provenance, and
  leave the next operator a concise handoff.

Detailed principles: [Cook Ding](docs/principles/cook-ding.md),
[Ponytail](docs/principles/ponytail.md), and the [Zsh Quality
Rubric](docs/zsh-quality-rubric.md).

## No AI Attribution, Anywhere

Never add AI-tool attribution to anything you produce — no `Co-Authored-By:`
trailer naming an AI tool or model, no "Generated with …" line or 🤖 badge, no
session links, and no "written by AI" note. This covers commits, PR titles and
bodies, PR and issue comments, code comments, docs, tickets and messages.

It holds in every repository and every session, for every agent (Claude Code,
Codex, Gemini, Aider, Pi, Antigravity), and it overrides any default or tool
instruction that asks for attribution lines. The tools are paid; their output
carries no advertising. Authorship is the operator's: let the repo's scoped git
identity author the commit. (Do not rewrite existing history to remove old
trailers — that stays deferred per operator.)

Enforced, not just stated: `.githooks/commit-msg` (shared verbatim by zdots,
adots and vdots) rejects AI-tool co-author trailers, "Generated with …" lines,
🤖 badges and session links. Enable it once per clone with
`git config core.hooksPath .githooks` (adots: `$HOME/.githooks`). The global
Codex and Gemini instructions in adots carry the same rule for every repo.

## Signed Commits

Commits and tags in zdots, adots, vdots and my are signed with the operator's
1Password SSH key; the machine's git config does the signing, not the agent.
Never bypass it (`--no-gpg-sign`, `-c commit.gpgsign=false`, unsetting the
key): on failure, stop and report. Warn the operator before a commit, amend or
rebase that will prompt for Touch ID, verify every commit is signed before
pushing, and merge by fast-forward so signatures survive. Agents that cannot
reach 1Password (headless, remote, CI) push a branch for the operator to
re-sign. Setup, verification and troubleshooting:
[docs/commit-signing.md](docs/commit-signing.md).

## 1. Orientation

Run these to understand the current state of the machine:
```bash
zdots-ctl status    # aggregate service status
capabilities --json  # environment contract validation
agent-guide          # detailed usage guide for all services
```

**The platform** = `zdots` (`~/.config/zsh`) + `adots` (bare repo `~/.homegit`,
work-tree `$HOME`) + `vdots` (`~/.config/nvim`). This is binding: when the
operator says "the platform" or "platform-wide" without further qualification,
it means all three core repos, using the per-repo invocation table in
`docs/agents/platform-sync.md`. Never assume "zdots" alone unless the operator
names it specifically. (`my` at `~/my` is an optional, decoupled private vault
per ADR-0004 — opt-in via `$ZDOTS_VAULT_ROOT`, not a core platform dependency.)

Current component topology and PATH ownership: [docs/platform-map.md](docs/platform-map.md).
Platform governance and host/agent contracts: [docs/constitution.md](docs/constitution.md).

**Work-extension hook surface (Z-262).** None of the three core platform repos
carries any tenant/employer identity — that lives entirely in a separate,
untracked repo at `${ZDOTS_WORK_EXT:-~/.config/zdots-work}` (own history, own
remote, never a submodule), loaded by `conf.d/31-work-ext.zsh` if present.
See §10 for the PHI-pattern overlay contract and `.zdots.local.example` for
the full env-var hook list (`ZDOTS_WORK_EXT`, `ZDOTS_K8S_DEFAULT_NS`,
`ZDOTS_APP_LOG`). adots/vdots have no work-extension touchpoints as of
this writing; if one is ever needed there, give it the same
gitignored-local-override treatment, never a tracked identifier.

**Work-machine repository delineation & Git identity boundary.**
When operating on a work machine, keep personal open-source repos (`zdots`, `adots`,
`vdots`) strictly delineated from corporate repositories to prevent bidirectional leakage:
- **No corporate leakage into open-source:** Platform commits must never carry
  corporate email addresses (`@company.com`), internal hostnames, tenant secrets,
  or proprietary patterns. Run `bin/secret-scan` before committing.
- **No personal leakage into work:** Corporate repos must default to the work identity.
- **Deterministic resolution:** Scoped automatically via `~/.config/git/config`
  (`includeIf` rules). Any commit inside `~/.config/zsh`, `~/.homegit`, or
  `~/.config/nvim` resolves to `mike@just3ws.com`; all corporate repos default to
  the work identity. Verify with `git config user.email` before creating commits.
- **Keep tweaks minimal:** Do not undertake broad platform refactoring on a work host.
  Restrict changes to necessary portability or environment accommodations, and
  backport generic improvements upstream via the migration report.

**Bootstrapping onto a new or pre-configured work computer with AI agents:**
- **Pre-configured work computer (`docs/work-migration-playbook.md`):** Always follow the 10-phase [Work Machine Migration & AI Agent Onboarding Playbook](docs/work-migration-playbook.md). Never run an unconditional `adots` restore or overwrite pre-existing corporate `~/.ssh`, 1Password agent wiring, `~/.gitconfig`, or `~/.config/mise/config.toml`. Configure `~/.config/zsh/.zdots.local` with `ZDOTS_CONTEXT=work` (and `ZDOTS_POSTGRES_VERSION=17` when PostgreSQL 17 is installed) **before** running `bin/bootstrap`, pause after Phase 1 to present the **Reconciliation Matrix** for operator approval, scaffold `~/my` exclusively via `adots-my prepare --apply` (never clone the personal `~/my` vault), and conclude with the Phase 10 Upstream Reconciliation & Delta Report.
- **Fresh machine (`docs/bootstrap-playbook.md`):** Use the [Fresh Machine Bootstrap Playbook](docs/bootstrap-playbook.md) and [Work & Personal Setup Contract](docs/work-profile.md).

## 2. Token Optimization (RTK)

**Rule:** Always proxy high-output commands through `rtk`.

- **Automatic hook layer:** `~/.gemini/hooks/rtk-hook-gemini.sh` (`rtk hook gemini`) rewrites supported commands (`git`, `rg`, `grep`, `ls`, `docker`, `rspec`, etc.) before execution, and `~/.gemini/hooks/rtk-summary-gemini.sh` wraps single high-output platform checks (`bats`, `bin/check`, `zdots-doctor`, `zdots-ctl status`) in `rtk summary`.
- **Explicit proxy:** Prefix compound chains (`&&`, `|`), `tokei`, and any other noisy/custom commands with `rtk` (`rtk summary --shell zsh '...'`, `rtk tokei`) directly so intent is explicit and hook gaps are covered.
- **Escape hatch:** Use `rtk bypass <cmd>` only when condensed output hides required detail (empty, garbled, or contradicting exit code).

| Workflow | Patterns |
|---|---|
| **Git** | `rtk git status`, `rtk git diff`, `rtk git log` |
| **Infra** | `rtk docker logs`, `rtk fly logs` |
| **Analysis** | `rtk tokei`, `rtk summary <cmd>` |

## 3. Tool Selection

### Rule zero: zdots first, always

**Before reaching for any external or generic tool, check whether zdots already provides it.**
`~/.config/zsh/bin` is always on `PATH` regardless of working directory.
In a project directory, `./bin` is also on `PATH` — commands run without the `./bin/` prefix.

```bash
zdots-ctx hydrate tooling-catalog   # compact command index + task-to-tool scenarios
zdots-ctx query tooling:<name>      # full --help for a specific command
zdots-ctx query --semantic "start a service"  # natural-language lookup
```

The catalog is rebuilt whenever `bin/` changes and refreshed every 7 days. If a command appears in the catalog, it works as-is — no path prefix, no install step.

**If zdots doesn't have it:** file a request with `zdots-issue --type request "I need X for task Y"` and work around it at the task level. Do not reach for an external tool and do not patch zdots infrastructure yourself.

Full tool reference with usage examples: [docs/tooling.md](docs/tooling.md)

### Colima / Docker — always use the interface, never probe directly

```bash
colima-status --json       # authoritative JSON: healthy, socket path, docker_host
colima-status socket       # just the socket path — DOCKER_HOST="unix://$(colima-status socket)"
colima-status --json | jq -r .docker_host   # same value, already unix://-prefixed
colima-status health       # exit 0 = up; exit 1 = down
```

**Never hardcode the socket path.** The socket moved from `~/.colima/` to `~/.config/colima/` in recent colima versions. Scripts that hardcode the old path silently miss the socket and burn tokens looping on false negatives. `colima-status` tries both locations and warns loudly when it finds the legacy one.

**By task:**

| Need | Tool |
|---|---|
| Multi-file reasoning | `zaider` (Aider wired to local llama.cpp); use `zpi` for read-only exploration |
| Interactive code edit | `zaider` |
| Low-priority / background edits | `laid` — `zaider` at nice +19, reduced threads |
| Scripted inference | `ai-query` |
| Context reduction | `rtk` |
| Full codebase context | `repomix --output context.xml` |
| Explore command analytics (SQLite) | `litecli ~/.local/state/zdots/history.sqlite3` |
| Explore knowledge base (PostgreSQL) | `pgcli -U zdots_ro my` |
| Pivot/analyze command_runs | `visidata ~/.local/state/zdots/history.sqlite3` |
| Script SQLite queries | `sqlite-utils query <db> "SELECT ..."` |
| Inspect Redis analytics buffer | `redis-cli KEYS 'zdots:cmds:*'` |
| Rotate a service log (compress + truncate in-place) | `log-rotate <service>` |
| Colima/Docker status (always) | `colima-status --json` |
| Docker socket path | `colima-status socket` |
| Verify AI stays on loopback | `sudo bandwhich` |
| Run tests once | `bats tests/` |
| Run tests on save | `watchexec -e zsh,bash,bats -- bats tests/` |
| Check YAML validity | `yamllint etc/phi-patterns.yaml` |
| Secret scan before commit | `bin/secret-scan` (or `gitleaks detect`) |
| Sanitize archived Ruby/Rails repo | `zdots-sanitize scan <dir> -o report.json` (anonymized report + surgical `apply`) |
| Video/audio knowledge ingest | `zdots-ingest-media <url\|file>` (`ingest-media` skill) |
| Local audio transcription | `ztranscribe <url>` (`recipes/yt-transcribe`) |

## 4. Project Protocols

- **Tasks:** Use the `backlog` CLI. See [docs/backlog.md](docs/backlog.md).
- **Environment:** Use `ztask start <id>` when starting work to hydrate context.
- **Knowledge Base:** Use `zdots-ctx query`, `zdots-ctx query --semantic`, and `zdots-ctx hydrate` before claiming missing context. See [docs/wiki/AI-and-Knowledge-Layer.md](docs/wiki/AI-and-Knowledge-Layer.md).
- **Observability:** This is an observable session linked to the shell via `gemini-invoke`. Every tool call you make is tracked.
- **Standards:** Follow the [Zsh Quality Rubric](docs/zsh-quality-rubric.md).
- **Setup & Work Migration:** See [SETUP.md](SETUP.md), [docs/work-migration-playbook.md](docs/work-migration-playbook.md), [docs/bootstrap-playbook.md](docs/bootstrap-playbook.md), and [docs/work-profile.md](docs/work-profile.md).
- **Testing:** See [docs/testing.md](docs/testing.md).

---

## 5. Shared Platform Coordination

When a task explicitly requests a zdots change, work within that scope and
trace callers before changing shared behavior. If zdots fails unexpectedly
outside the requested work, report it with `zdots-issue` and avoid an unrelated
fix. The operator owns cross-repo sequencing and service-level decisions.

```bash
zdots-issue "Short description"
zdots-issue --type question "Does zdots support X?"
zdots-issue --type request "I need X to complete Y"
```

## 6. Reference

| Service | Manager | Doc |
|---|---|---|
| AI (llama.cpp) | `llama-ctl` | [docs/llama-cpp.md](docs/llama-cpp.md) |
| Transcription | `whisper-ctl` | [README.md](README.md) |
| OTel | `otel-collector` | [docs/otel-collector-guide.md](docs/otel-collector-guide.md) |
| Observability | `jaeger-ctl` (`zsvc jaeger`; OpenObserve retired) | [docs/otel-collector-guide.md](docs/otel-collector-guide.md) |
| Diagrams | `zdots-diagrams` (`build` / `check`) | [docs/diagrams/README.md](docs/diagrams/README.md) |
| Orchestrator | `zdots-ctl` | [README.md](README.md) |

## 7. Database

| Attribute | Value |
|---|---|
| Database | `my` (PostgreSQL) — do **not** use `zdots` (unrelated legacy schema) |
| Schema owner | `zdots-brain` via Sequel migrations in `db/migrations/` |
| Migration user | OS user (superuser) via `ZDOTS_MIGRATION_URL` |
| App user | `zdots_rw` — write access via `zdots-ctx` only |
| Read-only | `zdots_ro` — SELECT only, safe for ad-hoc queries |
| App connection | `ZDOTS_DATABASE_URL=postgresql://zdots_rw@/my` |
| Migration command | `zdots-ctx migrate` |

Safe exploration: `psql -U zdots_ro my`

Do **not** set `DATABASE_URL` — it has no owner in this stack and causes confusion. Use `ZDOTS_DATABASE_URL` for app connections and `ZDOTS_MIGRATION_URL` for migrations.

## 8. AI Stack

Local inference is the default (`ZDOTS_AI_MODE=local`). **Oh-My-Pi (`zomp`)** is the
primary multi-role AI coding surface, unifying local `llama.cpp` with frontier
models; see [OMP.md](OMP.md) and [docs/agents/ai-surface.md](docs/agents/ai-surface.md).
- **Work (`ZDOTS_CONTEXT=work`)**: **Claude Code + Local LLM (`llama.cpp`)** is the
  immediate primary pair (`zomp` runs strictly local `--offline` unless an
  employer-sanctioned `ZDOTS_WORK_AI_GATEWAY_URL` is set). Cloud consumer lanes
  (`--hybrid`, `--or`, `omp-gateway-ctl import-keychain`) are hard-blocked.
- **Home**: **OMP (`zomp --hybrid`) + `omp-gateway-ctl`** (`127.0.0.1:11509`/`11510`)
  routes `smol` tasks to local `llama.cpp` ($0, zero quota burn) and `default`/`plan`/`slow`
  across authenticated frontier accounts (Gemini, Codex, Copilot, OpenRouter, HF)
  with automatic `429` rollover.

Legacy/auxiliary lanes (`zpi`, `zaider`) remain documented in `PI.md` and `AIDER.md`;
interactive cloud prompts are not scrubbed, so never include PHI, secrets, or credentials.

| Tool | Purpose | Invocation |
|---|---|---|
| `zomp` | Primary multi-role AI agent (`OMP.md`) | `zomp` (local), `zomp --hybrid` (home), `zomp --work-gateway` (work) |
| `omp-gateway-ctl` | Loopback multi-account broker/gateway | `omp-gateway-ctl status\|start\|login\|accounts` |
| `zai` | Unified local engine router | `zai [--local\|--apple\|--pi\|--omp\|--aider] "task"` |
| `ai-query` | Scripted / piped inference | `ai-query "prompt"` or `cmd \| ai-query "task"` |
| `zdots-ask` | Domain-aware prompt router (local LLM) | `zdots-ask "prompt"` or `zdots-ask --domain ruby "..."` |
| `zdots-quiz` | 14-case capability probe for local model | `zdots-quiz --quick` (3 cases) or `zdots-quiz` (full) |
| `zaider` | Aider wired to local llama.cpp | `zaider` (from any repo directory) |
| `laid` | Low-priority Aider | `laid` (nice +19, reduced threads) |
| `zdots-ctx query` | Search local knowledge base | `zdots-ctx query <term>` |
| `zdots-ctx hydrate` | Context blob for AI tasks | `zdots-ctx hydrate [tag]` |

**Endpoint:** `ZDOTS_AI_ENDPOINT` (default `http://127.0.0.1:11500`). Override in `.zdots.local` to point at a remote LAN machine.

**Aider context management** (7B model — be deliberate):
- `/add file.rb` — add only what you're editing
- `/drop file.rb` — free context when done
- `/clear` — wipe history between tasks
- `/tokens` — check budget before adding large files

## 9. Vocabulary & Communication Standards

Zdots has formal vocabulary. The concept registry is **live data** — built from
decision-009/Z-151, queryable via:

```bash
zdots-ctx concept <slug>              # look up a term
zdots-ctx concept resolve <word>      # resolve alias → canonical term
zdots-ctx concept <slug> --json       # machine-readable
```

`CONTEXT.md` remains the prose reference. Use exact terms consistently in code,
commits, PRs, and conversations.

**Core Terms (always use exact form):**

| Term | Do NOT Use | Reason |
|---|---|---|
| **Platform Service** | service, microservice, daemon | Specific lifecycle model (start/stop/restart with health probes) |
| **Seam** | boundary, interface, API, facade | Specific meaning: place where behavior changes without editing in place |
| **Knowledge Layer** | Intelligence Suite, ML layer, AI layer | Exact name; not interchangeable |
| **Session Residue** | capture, transcript, session log, record | Specific meaning: raw distillation with intent/result/summary |
| **Lesson** | note, doc, article, knowledge unit | Specific meaning: curated, atomic, tagged |
| **Methodology** | best practice, pattern, principle | Specific meaning: synthesized from multiple lessons |
| **Message Hygiene Pipeline** | sanitizer, scrubber pipeline, cleaning | Specific stages: normalize, then PHI scrub (order matters) |
| **PHI Scrubber** | PHI scrubbing, redactor, scrubber | Noun: the component; not the verb "scrubbing" |
| **Virtuous Loop** | feedback loop, cycle, learning loop | Specific pattern: Work → Capture → Curate → Infer → Repeat |
| **Workflow** | pipeline, job, script, task | Declarative, composable, observable (not imperative shell script) |
| **Alert** | alert rule, notification, trigger | Specific: condition-based, with actions and thresholds |
| **Capability** | feature, service, function, operation | Discoverable facility with live availability evidence |

**Why Vocabulary Matters:**

1. **Precision:** "Seam" means a specific pattern; "boundary" is vague. Using exact terms prevents miscommunication.
2. **Searchability:** When agents search code for "Seam", they find the pattern. Searching "boundary" finds noise.
3. **Load-bearing decisions:** Terms like "Session Residue" vs. "transcript" encode design choices (why it's not just logs).
4. **Consistency:** Exact vocabulary across code, docs, and PRs makes the system understandable.

**In Commit Messages:**

Use present-tense verb + domain noun. Example:
```
fix(phi-scrubber): consolidate into canonical Go binary (ADR-0002)

PHI Scrubber had dual implementations (bash, Ruby) with contract-test-only
enforcement. Risk: silent divergence on suppress-flagged patterns.

Solution: Canonical Go binary with thin adapters. Benefits: single source of
truth, RE2 engine matches collector, eliminates 3-engine drift.

Related: ADR-0002, DSL Matrix (Gap 1)
```

**In Issues & PRs:**

```
Title: PHI Scrubber unification — move redaction to Go binary

Body:
## Problem
Dual-impl sync burden; silent divergence risk.

## Solution
Canonical Go binary (cmd/zdots-phi-scrub/), bash/Ruby adapters call it.

## Benefits
Single source, contract-test clarity, RE2 parity.

## Related
ADR-0002, Service Registry deepening (blocks on this)
```

**In Documentation:**

- Reference `CONTEXT.md` for prose definitions. Verify the canonical slug with
  `zdots-ctx concept resolve <word>` — the registry (decision-009/Z-151) is now live.

**In Code Comments:**

Only comment WHY, not WHAT. Use vocabulary consistently:

```bash
# Bad: "This function scrubs PHI from input"
# (too obvious; uses "scrub" as verb)

# Good: "Apply the PHI Scrubber before inference"
# (references component by name; reader can look up semantics in CONTEXT.md)
```

---

## 10. PHI Operating Mode

This codebase operates near protected health information. The following rules are **non-negotiable** and enforced at the kernel/OS boundary — not just by convention.

**Hard rules:**
- `ZDOTS_AI_MODE=local` is the default. Never change it to `cloud` without an explicit security review for that machine.
- `ZDOTS_CAPTURE_ENABLED=0` until `ZDOTS_DB_ENCRYPTION_KEY` is provisioned in Keychain and DB encryption is verified.
- `ZDOTS_CMD_ANALYTICS=0` on work machines — `.zdots.work` enforces this. Never enable it without checking `ZDOTS_CONTEXT`.
- All AI calls pass through `lib/phi_scrubber.bash` before sending. The scrubber is the **first** gate, not the last — do not send raw patient records.
- All shell commands pass through `_zca_redact` (suppress + scrub) before reaching the analytics store. Suppress-flagged commands (connection strings) are dropped entirely — not redacted. This is enforced in `conf.d/56-cmd-analytics.zsh`.
- `lib/ai_boundary.bash` enforces locality: exits 2 if `ZDOTS_AI_MODE=none`, exits 1 if endpoint is not loopback/RFC-1918 in local mode.
- To add a PHI or credential pattern, edit `etc/phi-patterns.yaml` **only**. The single sanctioned extension is the work-extension layer (`${ZDOTS_WORK_EXT:-~/.config/zdots-work}/phi-patterns.d/*.yaml`, Z-262): tenant fragments that `zdots-otel-phi-compile` merges at compile time. A fragment may add whole patterns, or add tenant-verified non-PHI route exemptions to a `redact_all_except` structural rule — it cannot edit or remove a base pattern, and the live `--probe` gate must still pass. No other file may define patterns. The registry auto-compiles at shell startup and applies to all layers.

**Audit trail:**
- Every PHI-adjacent operation emits to macOS Unified Logging: `subsystem=com.zdots category=phi-boundary`
- Query: `log show --predicate 'subsystem == "com.zdots"' --last 1h`
- This survives OTel being down and cannot be cleared without root.

**Verify posture:** `zdots-ctl check` (hard-fails on FileVault/SIP; checks AI mode, capture, history-redact, llama-server bind, model provenance).

Full policy: `backlog/docs/doc-002 - PHI-Safety-Policy.md`

## Panoramic View instrumentation

Read `.agents/skills/panoramic-view/SKILL.md` before inspecting or changing
Panoramic evidence. Panoramic View is permanent instrumentation for normal
runs; the synthetic tracer is its control test. Preserve separate operational
and control cohorts. Compare by workflow and stable checkpoint ID, and retain
version, journey, run, and correlation identities. Calibrate representative
operational samples before proposing numeric SLO targets. `mp panoramic runs`,
`journey`, `compare`, and `calibrate` are read-only. `evaluate-slos` writes
window results but sends no Alerts under the default calibration-only policy.
Never use `zdots-ctx worker status`: it starts a worker in this environment.

<!-- groma:start -->
## Groma

This project uses Groma. Before you scan, inspect, or curate architecture, or change files for a Backlog task, run `groma agent-instructions` and read the guide it names for that job. When it reports a first scan, ask the user whether they want you to curate the architecture. Do not edit Groma-owned architecture files directly.
<!-- groma:end -->
