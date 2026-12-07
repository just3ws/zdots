# Gates and Waits

> Where did the time go, and whose is it to make cheaper?

Panoramic View instruments a workflow the machine runs: journeys, runs, checkpoints, and gate decisions. Gates and
Waits applies the same model to work that people and agents do together. A piece of work moves through gates. The
time between them is wait. Laid on one time axis, the gates and the waits show where the loop is slow and who can
make it faster.

## The Parts

| Part | Meaning | Panoramic View counterpart |
|---|---|---|
| **Work item** | The unit of work and its join key (a pull request, a ticket, a task). Every fact about the work hangs off its key. | `journey_id` |
| **Gate** | A real act with an owner and a time: the plan checked, the failing test committed, the passing commit, the review asked, the approval, the merge. | A gate decision (`gate_id`) |
| **Stamp** | The recorded time of a gate, read from its source. | A checkpoint marker |
| **Wait** | The time between one gate's end and the next gate's start. | Handoff latency |
| **Run** | One execution inside a gate (a test run, a scenario run, a build), with its own steps and costs. | `run_id` |
| **Span** | A timed part of a gate or run, classed by what it is and whose it is to make cheaper. | Checkpoint execution or queue wait |

## The Rules

1. **Every time comes from a tool result.** A commit's date, a log line by its id, a pull request's `createdAt`, a run
   record, or the clock (`date -u`). Never a typed time and never an estimate.
2. **Every gate has an owner.** An act nobody owns isn't a gate. Name the role, not a guess.
3. **A wrong stamp gets a correction, never a silent edit.** Keep the fix and the reason beside the stamp.
4. **Wait is a measurement, not a failure.** Grey time between gates is the slow handoff. It belongs to whoever the next
   gate waits on.
5. **Runs nest under the gate that made them.** A run's cost is part of its gate, so a slow run shows where it hurts.
6. **Rank by cost, then name the owner.** The loop gets cheaper where it hurts, not where it's easy to see.
7. **Read-only on every source.** The view reads commits, logs, and run records. It never writes them.
8. **Calibrate before setting targets.** As with Panoramic View: sample counts visible, percentiles, no targets from
   one run.

## Reading the Waterfall

| A costly span that is | Points at | Whose |
|---|---|---|
| Waiting on a single worker | A smaller working example, or more workers | The example's owner, or the environment's |
| Steps under test | A shorter walkthrough or a cheaper check | The work's owner |
| Session setup (page load, sign-in) | The environment | The environment's owner |
| Grey wait between gates | A slow handoff | Whoever the next gate waits on |
| Outside the runs, inside a gate | Checks, compares, reruns | The gate's owner |

A common finding: the code takes minutes and the plan and its answers take most of the day. That's the number worth
showing, because it says where to invest.

## Where It Fits

- **Panoramic View** measures the machine's workflows with durable evidence (`mp panoramic`). Gates and Waits measures
  the work around them with the same identities: a work item is a journey, a run is a run, a gate is a decision.
- **Snake in a Can** decides whether to open the can. Gates and Waits measures how long each can took, and why.
- **The Virtuous Loop** (Work → Capture → Curate → Infer → Repeat) needs a measure of the work. The waterfall is that
  measure: it turns each loop into evidence for the next one.

## Boundaries

The concept lives here. Each machine's data and tools stay with that machine. A work machine's gate files, run records,
and dashboards stay local to it and never enter this repo. What comes back here is the method, never the data.
