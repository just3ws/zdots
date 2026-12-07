# Platform Service Plane

`zdots-ctl` owns the core platform lifecycle. `zsvc` owns registered
components; project routes and Homebrew-managed applications can have separate
lifecycle boundaries. `tests/platform_e2e.bats` covers live service contracts.

The [System Atlas](system-atlas.md) is the interactive, read-only LAN overview.
The `lan.just3ws.com` nginx vhost exposes only the statusd map and its small
service-state snapshot; the full status console remains on `zdots.localhost`.

Use this page when the question is: "Is zdots ready to run?"

## Stable State

Assess required services separately from on-demand and optional components:

| Layer | Command | Stable signal |
|---|---|---|
| Core lifecycle | `zdots-ctl status` | required services are healthy; Colima may be stopped when not needed |
| Registered services | `zsvc list` | inspect each registered service; the optional bus coordinator may be parked |
| Health detail | `zsvc health --json` | inspect per-service states. Current aggregate is `healthy=false` because stopped Colima and unregistered optional coordinator count as failures; Z-355 tracks the policy mismatch |
| Core capability | `capabilities --json` | `health_errors=0` is the current required-platform health signal |
| Core URLs | `zsvc health --json` | the built-in probes cover core URLs only; use `zdots-endpoints` for all configured project hosts |
| Live E2E | `bats tests/platform_e2e.bats` | run when requested; the suite is not run as part of this map refresh |

Run live probes outside restricted sandboxes. Sandboxed agents can see false
negatives for loopback TCP, launchctl, Docker, Postgres, and Redis even when the
machine is healthy.

```bash
zdots-ctl status
zsvc list
zsvc health --json
zdots-endpoints
bats tests/platform_e2e.bats
```

## Service Map

```mermaid
flowchart TB
    operator["operator / agent"] --> ctl["zdots-ctl\nplatform orchestrator"]
    operator --> zsvc["zsvc\nper-service control"]

    ctl --> jaegerctl["jaeger-ctl\ntrace backend"]
    ctl --> otelctl["otel-collector\nhost collector"]
    ctl --> llamactl["llama-ctl\nAI + embed"]
    ctl --> brain["zdots-ctx status\nBrain readiness"]
    ctl --> redisprobe["redis-cli PING\ncache readiness"]

    zsvc --> llamactl
    zsvc --> otelctl
    zsvc --> jaegerctl
    zsvc --> nginxctl["nginx-ctl\nroot LaunchDaemon"]
    zsvc --> pglaunch["launchctl\npostgresql@18"]
    zsvc --> redislaunch["launchctl\nredis"]

    jaegerctl --> jaeger["Jaeger v2\ntraces + UI (:16686)"]
    otelctl --> jaeger

    subgraph LlamaCtl[bin/llama-ctl]
        LlamaServer[server]
        LlamaEmbed[embed]
    end

    LlamaServer --> llama["llama-server\n127.0.0.1:11500"]
    LlamaEmbed --> embed["llama-embed\n127.0.0.1:11501"]
    
    pglaunch --> postgres["PostgreSQL 18\nmy database"]
    redislaunch --> redis["Redis\nanalytics buffer"]
    nginxctl --> nginx["nginx\n:80/:443 local URLs + LAN Atlas"]
    nginx --> atlas["lan.just3ws.com\n/map → statusd :11600"]

    brain --> postgres
    redisprobe --> redis
```

## Startup Lifecycle

```mermaid
sequenceDiagram
    participant Op as Operator
    participant Ctl as zdots-ctl
    participant Jaeger as jaeger-ctl
    participant OTel as otel-collector
    participant AI as llama-ctl
    participant Brain as zdots-ctx
    participant Cache as Redis

    Op->>Ctl: zdots-ctl up
    Ctl->>Jaeger: start if the UI does not answer
    Jaeger-->>Ctl: :16686 reachable
    Ctl->>OTel: start if OTLP health fails
    OTel-->>Ctl: :4318 reachable
    Ctl->>AI: start llama-server
    AI-->>Ctl: :11500 /health
    Ctl->>AI: start llama-embed
    AI-->>Ctl: :11501 /health
    Ctl->>Brain: zdots-ctx status
    Brain-->>Ctl: Postgres + migrations reachable
    Ctl->>Cache: redis-cli PING
    Cache-->>Ctl: PONG
    Ctl-->>Op: platform status
```

## Component Lifecycles

| Component | Manager | Registration | Health | Logs |
|---|---|---|---|---|
| `llama-server` | `llama-ctl server` | user LaunchAgent `com.zdots.llama-server` | `GET :11500/health` | `~/.local/state/zsh/llama-server.log` |
| `llama-embed` | `llama-ctl embed` | user LaunchAgent `com.zdots.llama-embed` | `GET :11501/health` | `~/.local/state/zsh/llama-embed.log` |
| `otel-collector` | `otel-collector` / `zsvc otel` | user LaunchAgent `com.zdots.otel-collector` | OTLP HTTP `:4318` | `~/.local/state/zsh/otel-collector.log` |
| `jaeger` (Jaeger v2) | `jaeger-ctl` / `zsvc jaeger` | user LaunchAgent `com.zdots.jaeger` | `GET :16686/` | `~/.local/state/zsh/jaeger.log` |
| `colima` | `colima` / `zsvc colima` | Colima VM state (optional; container workloads) | `colima status` | `colima logs` |
| `nginx` | `nginx-ctl` / `zsvc status nginx` | root LaunchDaemon `sh.brew.nginx`¹ | `:80` listener and host probes | Homebrew nginx logs |
| `postgresql@<V>` | `zsvc postgres` | user LaunchAgent `sh.brew.postgresql@<V>`¹ | `pg_isready` and `zdots-ctx status` | Homebrew Postgres log |
| `redis` | `zsvc redis` | user LaunchAgent `sh.brew.redis`¹ | `redis-cli PING` | Homebrew Redis log |

¹ Homebrew 7 names service labels `sh.brew.<formula>`; older releases used
`homebrew.mxcl.<formula>`. `lib/brew-label.bash` resolves whichever plist is
installed. `<V>` is `ZDOTS_POSTGRES_VERSION` (default 18).

## Control Script Patterns

Service control scripts (`bin/*-ctl`) follow two patterns for registering with launchd.
Both delegate to `lib/svc-launchd.bash` primitives; the difference is whether the
binary runs directly or via a wrapper command.

### Pattern 1: Binary-based (llama-ctl)

Service is a compiled binary that runs directly with command-line arguments.

```bash
# lib/svc-launchd.bash provides the seam:
zdots_svc_launchd_register "$PLIST_LABEL" "$PLIST_FILE" "$BIN_PATH" "$LOG_FILE" "${ARGS[@]}"
```

Usage: `bin/llama-ctl`
- Resolves config (from metadata.bash or YAML)
- Builds args array: `--host`, `--port`, `--model`, etc.
- Passes binary + args to register
- launchd runs: `$BIN_PATH ${ARGS[@]}`

Environment variables (optional via `ZDOTS_SVC_ENV_KEYS`):
- `HOME ZDOTDIR ZDOTS_AI_PROFILE ZDOTS_AI_MODELS_DIR`

### Pattern 2: Script-based (jaeger-ctl, otel-collector)

Service is a wrapper script that performs setup (bind checks, config compilation)
before exec'ing the binary.

```bash
# lib/svc-launchd.bash provides the seam:
ZDOTS_SVC_ENV_KEYS="HOME ZDOTDIR" \
  zdots_svc_launchd_register "$PLIST_LABEL" "$PLIST_FILE" "$SELF" "$LOG_FILE" "serve"
```

Usage: `bin/jaeger-ctl`, `bin/otel-collector`
- Downloads/verifies binary (with sha256 pinning or version checks)
- Registers the *script itself* with the `serve` verb as the launchd target
- The `cmd_serve()` function:
  - Checks the bind address and that the config is present
  - Compiles or validates config
  - Sets environment variables
  - `exec`s the binary with the prepared config
- launchd runs: `$SELF serve`

Environment variables (optional via `ZDOTS_SVC_ENV_KEYS`):
- `HOME ZDOTDIR` (script needs to source lib/*.bash and read config files)

### When to use each pattern

| Aspect | Binary-based | Script-based |
|---|---|---|
| **Complexity** | Config is in YAML or metadata; simple args | Needs setup: creds, compilation, env setup |
| **Example** | llama-server (reads config flags) | otel-collector (compiled PHI scrub config) |
| **Binary source** | Homebrew formula | Custom download + sha256 verify |
| **Credentials** | In config file or metadata | In Keychain when needed, loaded by wrapper at boot |
| **New service?** | Start here | Graduate here if setup is needed |

### Adding a new service

1. Create `bin/my-service-ctl`
2. Source `lib/svc-launchd.bash` and any needed helpers
3. Implement `cmd_install()`:
   - Verify/download the binary
   - Resolve config (from file, metadata, or build defaults)
   - Call `zdots_svc_launchd_register()` with one of the two patterns above
4. Implement service verbs: `start`, `stop`, `restart`, `status`, `health`, `logs`
   - Delegate to `zdots_svc_launchd_*()` primitives from the library
5. Update `lib/svc-registry.bash` to register the service in the platform service map

## Lifecycle State Machine

```mermaid
stateDiagram-v2
    [*] --> NotRegistered
    NotRegistered --> Registered: install/bootstrap
    Registered --> Starting: start/up
    Starting --> Healthy: health probe passes
    Starting --> Degraded: process exists, health fails
    Healthy --> Restarting: restart/reset
    Restarting --> Starting
    Healthy --> Stopping: down/stop
    Degraded --> Restarting: zsvc restart <service>
    Degraded --> IssueFiled: unexpected manager behavior
    Stopping --> Registered
    Registered --> [*]: uninstall/manual cleanup
```

## E2E Coverage

`tests/platform_e2e.bats` validates the service plane as a user would depend on
it, not just that processes exist.

```mermaid
flowchart LR
    e2e["platform_e2e.bats\nlive service contracts"] --> registry["zsvc registry\nregistered services + aliases"]
    e2e --> ai["AI + embed\n/health"]
    e2e --> otel["OTel\n:4318"]
    e2e --> brain["Brain\nstatus + migrations + slugs"]
    e2e --> creds["Credential fence\npasswordless rejected\nKeychain accepted"]
    e2e --> routing["nginx\n:80 + upstream ports"]
    e2e --> ruby["Ruby\nlatest pin + gems"]
    e2e --> cache["Redis\nPING"]
```

| Test group | Proves |
|---|---|
| `zsvc` | services are discoverable, registered, running, and aliasable |
| AI | llama and embed ports answer HTTP health |
| OTel | collector accepts OTLP/HTTP on `:4318` |
| Brain | Postgres credentials, migrations, and captured methods work |
| Credential fence | `zdots_rw` rejects passwordless auth and accepts Keychain auth |
| nginx | local proxy listens and points at `11500` / `11501` |
| Ruby | active Ruby and default gems match the branch contract |

## Isolation Playbook

1. Use aggregate state first:

   ```bash
   zdots-ctl status
   ```

2. If one component is red, perform a deep health probe:

   ```bash
   zsvc health --json  # per-service detail; optional-service failures may affect aggregate health
   ```

3. Inspect the service registry and diagnosis:

   ```bash
   zsvc list
   zsvc diag <service>
   ```

4. Tail consolidated logs to see failures in real-time:

   ```bash
   zsvc logs all --paths  # list all log files
   zsvc logs all          # tail all logs at once
   ```

5. Restart only the failing component:

   ```bash
   zsvc restart llama
   ```

5. Re-run the live suite:

   ```bash
   bats tests/platform_e2e.bats
   ```

If a documented manager command contradicts its own health contract, file a
`zdots-issue` and stop before changing infrastructure internals.
