---
name: final-runs
description: Run the end game of a release phase: declare the final tip, run the final evidence (live runs against real programs, a full serial test run, an uninterrupted CI run on the tip), handle failures without rerunning to green, update the central pages, walk the owner through the items only they can do, and pause the fleet cleanly. Use when the last pull request of a phase has merged or is about to.
---

# Final runs

## 1. Declare the final tip
When the last code pull request merges, post one line on the status thread: "last PR merged", the full tip sha, which pull requests are still open and why they are held. From that moment **nothing merges to the integration branch** until the final runs end, except as described in 4.

## 2. The evidence
Three kinds, each on the exact tip, each posted as a labelled table with the sha:
- **Live runs.** The real programs the product wraps, run through the real binaries with a fake model (no money), one run each, no rerun. Run the stages one after another; some are load-sensitive and fail on a busy machine. Keep a status file per run.
- **The full serial test run.** The whole workspace on a clean checkout of the exact sha, serially, with the dangerous tests (process-group kills) and the real-service tests skipped by name; no rerun; every failure with file and line and a cause class.
- **The tip's CI run,** uninterrupted. Any merge starts a new run and cancels the old one, which is why nothing merges.

A rehearsal of the live runs earlier is fine, labelled as a rehearsal everywhere; it finds harness problems before the real run costs time.

## 3. Chunks and parallelism
- Stages can run in chunks (a stage list setting), which matters most after a failure: rerun only the stages a fix could touch.
- Parallel chains are possible when they use different runtimes, but they share a worktree, a build folder and fixed ports, and load-sensitive stages fail under heavy load. Only parallelize with separate worktrees, ports and a quiet machine, and only when time truly matters. Never change a running script mid-run.

## 4. A docs or workflow-only merge mid-run
A merge that changes no source files (a workflow file, docs) may land while live runs continue **if** the runs use already-built binaries and the script's end check classifies the moved tip by which files it touched. The runs are then recorded as "tip moved by a docs and workflow merge, source unchanged, evidence stands". This saves the time of a second CI cycle; use it only when the file list is checked.

## 5. When something fails
Cause first (file and line, the log), then classify: infrastructure (one documented rerun of only that job), registered flaky, or a real bug. A real bug gets a small fix pull request, reviewed, merged; the tip moves; rerun **only** the stages the fix touches, plus the tip's CI and the serial test run. A decision that needs the owner is asked in plain words while the other runs continue.

## 6. Central pages and the owner walk-through
When every run is in: update the status pages (the close-out comment, the central page) to the final state: what shipped, what was cut and why, known limits, the evidence list with shas and log locations, what waits on the owner.
Then walk the owner through their items **one at a time**, in plain words, using `templates/owner-ask.template.md`: what it is, why it needs them, your recommendation and why, what could go wrong, how it is undone, what follows. Do not batch; take their answer to each before the next. Anything that changes another machine needs their yes in words, with timing.

## 7. Hand-over and pause
- Prepare the final pull request text for the owner (what shipped by user-visible feature, what was cut, known limits, evidence). The owner raises and merges it into the protected branch; you never do.
- Sync the protected branch's newer commits into the integration branch **before** that pull request, through its own reviewed pull request, so the final pull request shows no conflicts.
- Then **pause the fleet**: empty every queue so the feeder idles, tell each session it is paused and what it should do when resumed (its local branches, what is parked), stop the watcher, keep the steerer up for the walk-through. Record the resume list.
