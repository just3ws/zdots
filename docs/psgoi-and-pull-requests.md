# PSGOI and Pull Requests

Two shapes for the platform repos (zdots, vdots, adots). A PSGOI brief works a
problem out before any code. A pull request reports the change after it.

zdots holds the source files. vdots and adots carry verbatim copies, the same
way they share `.githooks/commit-msg`.

| Shape | Source | Copies |
|---|---|---|
| PSGOI brief | `.github/ISSUE_TEMPLATE/psgoi.md` | vdots `.github/ISSUE_TEMPLATE/psgoi.md`, adots `~/.github/ISSUE_TEMPLATE/psgoi.md` |
| Pull request | `.github/PULL_REQUEST_TEMPLATE.md` | vdots `.github/PULL_REQUEST_TEMPLATE.md`, adots `~/.github/PULL_REQUEST_TEMPLATE.md` |

`tests/pr_templates.bats` checks the sections, and checks each copy that's on
the machine matches. A sibling checkout without the copy yet skips, so the
order I pull the three repos in never turns `make check` red.

## PSGOI

PSGOI stands for Problem, Symptoms, Goals, Objectives, Interventions. Use it
for an issue, a backlog task's description or a research note whenever the
fix isn't obvious.

- **Problem:** the gap in the platform's own terms, and what it touches
  upstream and downstream.
- **Symptoms:** what the code shows today: surfaces and boundaries, prior art,
  seams, baselines and gotchas. Cite `path:line`.
- **Goals:** the target state and the invariants that must hold.
- **Objectives:** observable conditions, each with how it's verified.
  `OBJ-n` IDs.
- **Interventions:** the moves, each tied to the objectives it serves
  (`INT-n [OBJ-n]`), with its seam and trade-offs. Open questions go here,
  each with who or what can answer it.
- **Sources:** where every claim came from, with a date or a sha.

The brief records what was true when it was checked: the `Verified` line
names the date and the sha.

## Pull Requests

A PR body is short and plain. A reader gets it in about 30 seconds. It is
never in PSGOI shape: the brief explores, the PR reports.

1. **Problem:** what's wrong or missing today, with a count or output from a
   check when there is one.
2. **Change:** what the PR does, as a short list. Each item names the test or
   check that shows it.
3. **Scope and Risk:** what's in, what's not ("Not in this PR"), which machines
   it touches and the way back.
4. **Checks:** the commands run, with counts. A test that failed before the
   change and passes after.
5. **After Pull** (optional): commands to run on each machine after the pull.
6. **Related** (optional): backlog IDs, decisions, ADRs, issues, other PRs.

No other top-level headings. Write in the first person, with no AI
attribution (the commit-msg hook and AGENTS.md carry that rule).

## Changing a Shape

Change the zdots source first, then copy it verbatim into vdots and adots in
the same round of PRs. The test fails while a copy on the machine differs.
