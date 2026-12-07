# A Local Search Index: Strategy and Lessons

Draft, 2026-12-07. Research note, not a decision. It records what I learned standing up a local full-text index
for a body of reference documents, and what zdots and adots can take from it.

## The Problem

I keep a growing folder of official reference documents: specifications, regulations, form instructions, and the
transcriptions I make of them. Agents and I need to find the right document fast. Searching the web each time is
slow and pulls in stale or unofficial copies. Grepping PDFs doesn't work.

## The Engine

Nogon (Homebrew `nogon`, formerly `hister`, AGPL-3.0) is a self-hosted search engine. It takes watched folders
(PDFs included), URL lists, sitemaps, and single URLs. It answers through a web UI, a CLI, an HTTP API, and MCP.
It stores everything in SQLite in its own data folder and sends no telemetry. Crawls follow robots.txt by default.

The engine is replaceable. The strategy below is what matters.

## The Strategy

1. **Roles are separate.** One owner decides what goes in (the corpus and its evidence). One owner runs the
   service (install, config, checks, the schedule). Everyone else searches. Consumers never crawl on their own.
2. **Curate first, crawl last.** The core corpus is a folder of downloads, each cataloged with its edition, source
   URL, and sha256. The index watches that folder. Nothing in it is crawled. A short curated URL list covers pages
   that aren't downloads. Crawls run only against an allowlist of hosts, with robots.txt on, a delay of a few
   seconds, and narrow depth. A bulk XML feed or an API beats a crawl. Never index whole sites: they hold millions
   of pages and the work uses a few hundred.
3. **The index points; the source is the authority.** A search finds the document. The agent then reads the
   cataloged file itself and cites its edition. Search results are never quoted as the rule.
4. **Current editions only.** When a new edition arrives, the old one leaves the watched folder. The index must
   follow. Two editions of one document double every hit and invite citing the wrong one.
5. **Two ways in, one service.** The CLI for scripts and people. MCP for agents, read-only tools only. Both hit the
   same loopback service.
6. **Score it before trusting it.** I ran a spike with known questions and known answers, scored hit (top 5), weak,
   or miss. Full-text found the right document 9 times in 13. That set the expectations below.

## What the Spike Showed

- Results are whole documents, never a page. The agent still opens the document for the page.
- Query terms are ANDed. Natural phrases ("less than", "end of file total") often return nothing. Short, distinctive
  terms work best.
- Short documents outrank long ones. My own transcriptions beat the official PDFs they came from.
- The default maximum file size (1 MB) would have skipped a third of the PDFs. I set it to 20 MB.
- The default crawl delay is 0. I set it to 3 seconds.
- One PDF with plenty of extractable text was never indexed and left no log line. The cause is still open.
- **The engine keeps a document after its file is deleted.** Its own `cleanup` command only drops files that no
  longer match the watched folders' rules, not files that are gone. I added a small prune command that lists the
  index's `file://` entries and deletes each one whose path no longer exists. It runs when the watched folder
  changes (launchd `WatchPaths`) and daily as a backstop.
- Semantic search is available (it takes a query prefix and a document prefix, which suit nomic's embeddings). I
  left it off until full-text misses enough to justify it.

## How It Runs

- A user LaunchAgent with `KeepAlive`, loopback only, on a port from my 40000–49151 range.
- Config in a versioned file under the machine's config repo. Data outside any repo, in an XDG data folder. A SQLite
  index doesn't belong in a git work tree.
- Health: an HTTP check in the machine's status command, and an age check on the prune's state file.
- The MCP server is registered per project, at local scope, with only the read tools.

## Findings for zdots

These are findings only. Nothing here changes zdots yet. Filed as Z-375 (the rename), Z-376 (MCP drift), Z-377
(full-text on encrypted columns), Z-378 (one inventory check), Z-379 (a search verb with a prune), and Z-380 (the
context-engine doc).

1. **zdots already runs this engine under its old name.** `Brewfile.home:18` installs `hister`. `bin/hister-sync`
   indexes my own site's sitemap and a craftsmanship reading list. nginx routes `hister.localhost` to port 4433
   (`docs/local-url-routing.md:37`, `etc/system-topology.json:232`), and `docs/platform-map.md:54` lists it. A
   second, separate instance now runs elsewhere on 46440 with its own config. Two setups of one engine is
   Connascence of Algorithm across repos.
2. **The upstream rename broke `bin/hister-sync`.** Homebrew renamed the formula to `nogon`. `/opt/homebrew/opt/hister`
   no longer exists, but `bin/hister-sync` builds its binary path from it. On any machine that has taken the rename,
   the tool fails. The name `hister` also appears in the Brewfile, nginx hosts, endpoints, bootstrap certificates,
   the topology JSON, and a docs contract test. One upstream rename touches about a dozen places.
3. **zdots' own retrieval layer is designed but not live.** The Brain (`my`) has pgvector with HNSW indexes and a
   `knowledge_chunks` table, but on 2026-12-07 `lessons` and `knowledge_chunks` had 0 rows and capture is off
   (`docs/rag-activation.md:7-9`). Only the tooling index (`bin/zdots-index-tools`, 127 rows) is populated, and it
   refreshes only when run by hand.
4. **Full-text search in the Brain can't use its indexes.** The GIN `to_tsvector` indexes sit on encrypted columns,
   so search decrypts every row and matches in Ruby (`lib/zdots/models/searchable.rb:9-36`). That's a full scan
   with indexes that do nothing.
5. **The service has no prune and no health check in zdots.** Hister runs as a Homebrew service (`sh.brew.*`), not
   through `lib/svc-registry.bash`, so `zsvc health` and `zdots-doctor` don't see it.
6. **MCP config has drifted.** `.mcp.json` registers an `o2` server whose `bin/o2-mcp` is gone, and its browser
   allowlist still names retired hosts.

## Lessons for zdots

1. **Pick one name and one owner for a service.** Register the search engine once in `lib/svc-registry.bash`, with
   its port in `etc/defaults.env` (ADR-0005), and derive every other mention from there. A rename should be a
   one-line change.
2. **Keep the engine behind a verb.** Callers use `zdots-search` (or `zsvc search`), not the engine's binary. Then a
   rename, a fork, or a swap to another engine stays inside one script.
3. **A full-text index is the cheap first layer.** Before the Brain's capture pipeline is switched on, a watched
   folder in a local engine gives useful search over documents I already have, with no embeddings and no PHI risk.
   Turn on semantic search only when the full-text misses are measured.
4. **Every index needs a deletion path.** Anything that watches files must also forget them. Test it: delete a file
   and confirm the index drops it.
5. **Score before trusting.** Keep a small question set with known answers beside each corpus, and rerun it when
   the engine, config, or corpus changes.
6. **MCP is read-only by default.** Expose search and fetch. Indexing, crawling, and deleting stay CLI verbs with
   their own checks.

## Lessons for adots

1. **adots owns where things live, not what runs.** The XDG layout belongs in adots' wiki: config in
   `~/.config/<tool>/`, data in `~/.local/share/<tool>/`, logs and state in `~/.local/state/<tool>/`. An index is
   data, never config, and never in a repo.
2. **Per-machine surfaces decide what's installed.** The search service belongs in a surface (`surfaces.conf`), so a
   machine that doesn't need it doesn't get it, and a machine that does gets the same setup every time.
3. **Record ports once.** adots has no port convention today. A short table (range, owner, purpose) in the wiki
   would stop two instances from picking ports independently.

## Open Questions

- Should the two instances become one service, with a corpus per watched folder, or stay separate per machine?
- Is the never-indexed PDF an extraction problem or a silent size or type rule?
- Which verb name wins: `zdots-search`, `zsvc search`, or something else?
