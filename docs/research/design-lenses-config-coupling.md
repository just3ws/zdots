# Design Lenses: Configuration, Coupling, and Complexity

Draft, 2026-12-07. Research note, not a decision. Three lenses I use to keep a system clean, efficient, and
maintainable, each applied to real cases in zdots and adots. The companion note
[A Local Search Index](local-search-index.md) supplies several of the cases.

The lenses answer different questions:

| Lens | Question |
|---|---|
| NIST configuration management | Where does a setting live, who may change it, and how do I know what's running? |
| Connascence | What else breaks when this changes? |
| Cognitive Complexity | How hard is this one piece to read? |

A change that helps one lens and hurts another hasn't helped.

## 1. Configuration as the Baseline (NIST)

The reference controls, by concern:

- **Baseline and settings:** SP 800-53 CM-2 (baseline configuration), CM-6 (configuration settings), CM-7 (least
  functionality), CM-8 (component inventory); SP 800-218 PW.9 (secure settings by default).
- **Change:** SP 800-53 CM-3 (change control), CM-5 (access restrictions for change).
- **Evidence:** SP 800-53 AU-12 (audit record generation), CA-7 (continuous monitoring).

What they mean for a personal platform:

1. **A policy number or an integration point lives in config, not code.** A port, a limit, a host allowlist, a
   path. The code holds a strict default for when the setting is absent.
2. **Every setting is validated when it's read.** A bad value stops the tool. Never a silent fallback.
3. **Each setting says who decided it and when.** One comment line is enough.
4. **The inventory is data.** Every running piece (Platform Service, LaunchAgent, MCP server, port) is listed once,
   in a file a check reads. If it isn't listed, it shouldn't be running.
5. **Defaults are safe and fit for use.** Check an upstream tool's defaults before trusting them.

### Cases

- **Good: one defaults file.** ADR-0005 made `etc/defaults.env` the canonical defaults. That is CM-2 and CM-6 in
  practice.
- **Gap: the inventory has drifted (CM-8).** `.mcp.json` registers an `o2` server whose binary is gone, and its
  browser allowlist names retired hosts. The service map still shows OpenObserve after its retirement. A check that
  compares the inventory against what actually runs would catch all three.
- **Gap: a Platform Service outside the registry (CM-8).** The search engine runs as a Homebrew service, not through
  `lib/svc-registry.bash`, so `zsvc health` and `zdots-doctor` can't see it.
- **Defaults that weren't fit (PW.9).** The search engine shipped with a 1 MB file limit (it silently skipped a third
  of the corpus) and a 0-second crawl delay (unfriendly to the sites it crawls). robots.txt on by default was right.
  I set both values in config, with a comment.
- **Good: least functionality (CM-7).** The search MCP server exposes read tools only. Indexing and deleting stay CLI
  verbs.
- **adots: protected local settings (CM-5).** The skip-worktree files (`.gitconfig`, `.zshenv`, `.claude/CLAUDE.md`
  and others) keep host-owned settings out of commits. The rule works, but it's only in handoff notes. It belongs in
  adots' wiki as a stated control: which files, why, and how to change one on purpose.
- **adots: no port register (CM-8).** Ports are recorded in my notes and in `etc/defaults.env`, not in one table
  both repos read. Two instances of one engine picked ports on their own.

## 2. Coupling (Connascence)

Connascence ranks coupling from weakest to strongest: Name, Type, Meaning, Position, Algorithm (static), then
Execution, Timing, Value, Identity (dynamic). Judge each by strength, degree (how many places share it), and
locality (how far apart they are). The moves: weaken the form, raise locality, lower degree.

### Cases

- **Name with a high degree.** ADR-0005 counted port `11500` in 42 files and `11501` in 15. That's Connascence of
  Meaning: a bare number whose meaning every file must agree on. `etc/defaults.env` turns it into Connascence of Name
  (`ZDOTS_AI_ENDPOINT`), and each file that switches to the name lowers the degree.
- **An upstream rename.** The search engine's formula was renamed from `hister` to `nogon`. The old name appears in
  about a dozen places: the Brewfile, `bin/hister-sync`'s binary path, nginx hosts, endpoints, bootstrap certificates,
  topology JSON, and a docs contract test. The binary path is already broken. That's Connascence of Name with a high
  degree, crossing several boundaries. The fix pattern: one verb (`zdots-search`) and one registry entry; everything
  else names those.
- **The same engine set up twice.** Two machines' configs run one engine with separate settings, ports, and sync
  tools. That's Connascence of Algorithm across repos: a fix to one (the prune, the file limit) doesn't reach the
  other. Either share one config template or accept the split on purpose.
- **Index and files must agree (Value).** A search index and the folder it watches are two copies of one truth. The
  engine kept documents after their files were deleted, so the two drifted. A deletion path (the prune, run on
  `WatchPaths`) restores the agreement. Every cache needs its invalidation.
- **Encryption and full-text (Value, and wasted work).** The Brain's full-text indexes sit on encrypted columns, so
  search decrypts every row and matches in Ruby (`lib/zdots/models/searchable.rb`). The index and the data no longer
  agree on a form, so the index does nothing. Either index a searchable form (for example, tokens hashed with a key)
  or drop the dead indexes.
- **Good: high locality.** The PHI patterns live in one file (`etc/phi-patterns.yaml`) with one sanctioned extension
  point. Strong coupling, kept in one place.

## 3. Readability (Cognitive Complexity)

Cognitive Complexity (G. Ann Campbell, SonarSource) scores how hard a function is to follow: each break in linear
flow adds one, and nesting adds more. It is a guide for judgment, not a gate.

What it suggests for shell-heavy platforms:

1. **Guard clauses over nesting.** Check and exit early; keep the happy path at the left margin.
2. **One verb, one job.** A script that installs, syncs, checks health, and prints help in one function is hard to
   read and hard to test. Split the verbs (`cmd_install`, `cmd_status`), as the service contract already asks.
3. **Name the boolean.** A long `[[ … && … || … ]]` becomes a small function with a name.
4. **Keep the prune small.** The search index's prune is one loop, one existence test, and one delete. It does one
   thing, which is why it was easy to test with a stub.

I haven't scored zdots' scripts yet. A pass with these rules over the longest `bin/` scripts is open work.

## What zdots and adots Can Take From This

The zdots cases are filed as Z-375 through Z-380.

1. **One register for what runs.** Every Platform Service, LaunchAgent, MCP server, and port, in one file a check
   reads. `zdots-doctor` fails on anything running that isn't listed, and on anything listed that's gone. (CM-8)
2. **Names, not numbers.** Keep moving ports and paths to `etc/defaults.env` names. Track the degree count over time.
   (CM-6, Connascence of Name)
3. **Engines behind verbs.** Callers use a zdots verb, never a vendor binary path. A rename or a swap stays in one
   script. (Connascence of Name, lower degree)
4. **Every copy needs its invalidation.** Index, cache, mirror: each has a stated way to forget what's gone, and a
   test that proves it. (Connascence of Value)
5. **Check upstream defaults.** Read a new tool's generated config before trusting it, and record each override with
   its reason. (PW.9)
6. **Write the adots controls down.** Skip-worktree, fast-forward landing, and the XDG layout are working rules. Put
   them in the wiki as controls, with the why. (CM-5)
7. **Read-only by default for agents.** MCP exposes search and fetch. Anything that writes stays a CLI verb with its
   own checks. (CM-7)

## References

- NIST SP 800-53 Rev. 5, *Security and Privacy Controls for Information Systems and Organizations*, CM, AU, and CA
  families. https://doi.org/10.6028/NIST.SP.800-53r5
- NIST SP 800-218, *Secure Software Development Framework (SSDF) Version 1.1*, practices PW.9 and PO.3.
  https://doi.org/10.6028/NIST.SP.800-218
- Page-Jones, Meilir. *What Every Programmer Should Know About Object-Oriented Design*. Dorset House, 1995.
- "Connascence." https://connascence.io
- Campbell, G. Ann. "Cognitive Complexity: A New Way of Measuring Understandability." SonarSource, 2017.
