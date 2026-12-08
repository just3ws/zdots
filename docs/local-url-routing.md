# Local URL Routing (nginx)

- **Applies to version:** `0931026.M3`
- **Last verified:** `2026-11-28`
- **Reconfirm by:** `2027-02-26`

![zdots Local TLS Reverse Proxy and Active URL Routing](diagrams/svg/local-url-routing.svg)

nginx fronts the local services behind friendly HTTPS URLs (mkcert TLS).
Loopback-only zdots vhosts use the `*.localhost` TLD (decision-011: RFC 6761 —
every resolver hard-wires it to loopback, no `/etc/hosts` entry needed, and no
mDNS/Bonjour name-collision exposure the way `.local` carries). `just3ws.localhost`
is owned by its own project (`~/github.com/just3ws/just3ws.github.io`)
independently — it is not a zdots platform service; nginx just fronts it on this
machine alongside the ones zdots does own. `my.localhost` and
`wwworkremote.localhost` are retired from the system.
It is a **root LaunchDaemon** in launchd's *system* domain because it binds the
privileged ports 80/443 — managed via `bin/nginx-ctl` (which uses `sudo launchctl`,
**never** `sudo brew services`, see `bin/nginx-repair`), and wired into `zsvc`.

## Topology

`zdots-endpoints` discovers deployed nginx names and probes them; use it for
live state. This table is the compact ownership map. The deployed nginx
configuration is machine state, partly managed by related repositories, so
changes to it must be reconciled with those owners and validated through
`nginx-ctl` (sudo required).

| Host(s) | Purpose / owner | Backend / request route | LAN hostname |
|---------|-----------------|-------------------------|--------------|
| `llama.localhost`, `embed.localhost` | Local inference / zdots | llama :11500; embeddings :11501 | Candidate `llama.lan.just3ws.com`, `embed.lan.just3ws.com`; not routed yet |
| `jaeger.localhost` | Observability / zdots | Bare-metal Jaeger v2 :16686 (`jaeger-ctl` / `com.zdots.jaeger`; OpenObserve `o2.localhost` retired) | Candidate `jaeger.lan.just3ws.com`; not routed yet |
| `zdots.localhost` | zdots status console | statusd :11600 | Candidate `zdots.lan.just3ws.com`; not routed yet |
| `lan.just3ws.com` | Trusted-LAN System Atlas; root opens `/map`, only `/map` and `/map.json` are served | statusd :11600, sanitized routes only | Active |
| `gemstash.localhost` | RubyGems cache / zdots | Gemstash :9292 | Candidate `gemstash.lan.just3ws.com`; not routed yet |
| `media-pipeline.localhost`, `pipeline.localhost` | media-pipeline project aliases | `/`, `/live/`, `/cable` → media-pipeline :32000 | Active `media-pipeline.lan.just3ws.com`; `pipeline.lan.just3ws.com` is a candidate |
| `nogon.localhost`, `www.nogon.localhost` | Nogon search / project | All paths → Nogon :4433 (`etc/nginx/servers/nogon.conf`) | Candidate `nogon.lan.just3ws.com`; not routed yet |
| `www.just3ws.localhost`, `just3ws.localhost` | just3ws portfolio / project | `/` static Jekyll site; bare name redirects to `www` (live streaming moved to `media-pipeline.localhost`) | Active `www.lan.just3ws.com` |
| `phalanxduel.localhost`, `play.phalanxduel.localhost`, `admin.phalanxduel.localhost` | Phalanx Duel / project | game :5173; admin :3103; demo :3333; telemetry :4318 / :5080 | Active project-owned `lan.phalanxduel.com`, `www.lan.phalanxduel.com`, `play.lan.phalanxduel.com`, `admin.lan.phalanxduel.com` |
| `observability.lan.phalanxduel.com` | Phalanx Duel observability gateway | `/jaeger/` → Jaeger :16686 (OpenObserve retired) | Active project-owned route |

The hostname families are intentionally split by ownership. Shared system
applications use `*.localhost` locally and candidate single-label
`*.lan.just3ws.com` names on the LAN. Only `lan.just3ws.com`,
`www.lan.just3ws.com`, and `media-pipeline.lan.just3ws.com` currently have
shared-family nginx routes.
Phalanx Duel keeps its `*.lan.phalanxduel.com` family, including the
path-routed observability gateway.
The Atlas source vhost allows only `/map` and `/map.json` on
`lan.just3ws.com`, and is active. See [System Atlas](system-atlas.md).

`www.just3ws.localhost` has **no backend process** — nginx serves the last
`jekyll build` output directly off disk (`try_files`). It cannot *receive* a
request-time query or run any logic.

## Wiring check

```bash
zsvc list                 # nginx now appears (system-domain state)
zsvc status nginx         # loaded + listening on :80
zsvc health nginx         # service health; 502 means nginx is up, backend down
zdots-endpoints            # inventory and probe deployed vhosts
nginx-ctl validate        # sudo nginx -t
```

## Current exceptions

| Host / boundary | Current evidence | Next decision |
|---|---|---|
| `my.local`, `dev.my.local`, `my.localhost` | Retired (ADR-0004); vhosts removed from nginx | Run `nginx-regen-certs --prune` to drop from TLS cert SANs |
| `wwworkremote.localhost`, `wwwr.localhost`, `lan.wwworkremote.com` | Retired from active nginx vhosts; `/etc/hosts` maps `10.36.1.149 lan.wwworkremote.com` | Intentional operator-pinned mapping; retain in `/etc/hosts` per operator direction |
| `play.phalanxduel.localhost`, `admin.phalanxduel.localhost` | Both return 502 while local game/admin development servers are stopped | Expected for on-demand project development; production deploy is independent and uses Fly's remote build path |
| `media-pipeline.localhost` | Endpoint probe reaches the app but reports its mkcert certificate as untrusted | Check local CA trust with `mkcert -install` if browsers reject the route; no trust-store change was made |
| `media-pipeline.lan.just3ws.com` | LAN DNS, trusted TLS certificate, Nginx vhost, and Rails host allowlist are active; `/up` returns 200 from `10.36.1.149` | Keep the DNS record pointed at the Mac's current LAN address and confirm `/up` after host or certificate changes |
| `lan.just3ws.com` | Active on this Mac; `/` redirects to `/map`, `/map.json` returns a sanitized snapshot, and `/docs` returns 404 | Verify DNS and certificate trust from each LAN client |
| `grafana.local`, `lgtm.local` | `/etc/hosts` still maps both to 127.0.0.1, but neither has an nginx vhost; Z-134 retired the services | Remove the stale mappings via privileged host-config maintenance; Z-356 tracks this. No change made here |
| Deployed nginx files | Each project owns its source; nginx serves copies under `/opt/homebrew/etc/nginx/servers/` | After a source change, sync/validate and reload through `zsvc reload nginx`; root lifecycle needs sudo |
| Retired certificate names | `nginx-regen-certs --dry-run --prune` reports three removable SANs; the current shared certificate still contains them | Review the dry-run and apply `nginx-regen-certs --prune` when ready |

> Resolution note: zdots-owned loopback vhosts use `*.localhost`; macOS
> resolves these to loopback without `/etc/hosts` entries (decision-011).
> The `/etc/hosts` mapping `10.36.1.149 lan.wwworkremote.com` is an intentional
> operator-pinned resolution record; do not prune or flag it.
> `/etc/hosts` still contains retired `grafana.local` and `lgtm.local` aliases;
> Z-356 tracks their removal. A rollback copy exists on Dock_1TB. The edit
> requires operator sudo authentication and has not been applied. A `000` from
> `curl` in a sandboxed/non-interactive context may be a resolver artifact. A
> `200` where you expect a different backend may mean `curl` followed a
> redirect — check with `--max-redirs 0` before trusting a green health check.
