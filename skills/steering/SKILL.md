---
name: steering
description: Run one AI session as the steerer of a team of other AI sessions (builders, reviewers, CI watchers) on a software project: keep every worker fed from queues, route reviews, gate merges, watch for trouble, and ask the owner only what is truly theirs. Use when several AI sessions work in parallel toward one goal and someone must keep them busy, correct and safe.
---

# Steering

One session is the **steerer**. It does not write code and does not review. It keeps the others busy and correct, keeps the owner informed in plain words, and learns from every mistake.

## Inputs to ask the owner for (once, then keep them)
1. **Goal and finish line.** What "done" means, with explicit exclusions (for example "everything except the items that need me").
2. **Roster.** The explicit list of sessions: name, host, kind (builder, reviewer, specialist), role, model. Sessions not on the list are ignored.
3. **Rules of the road.** Which branches may be merged into, which never; what stays private; what needs the owner's yes; whether reviews are mandatory.
4. **Resources and limits.** The machines, which may be changed without asking, budget caps, the model per role.
5. **Reporting.** Where updates go (a comment thread, a dashboard, a message) and when the owner wants to hear.
6. **Standing preferences.** For example plain words, no code, one question at a time.

No task list is needed: the steerer builds the queues from the goal.

## The loop
Every cycle, in this order:
1. Read the watcher's events (chapter 3).
2. Act on each: arm a gate, send an order, refill a queue, or note that it is noise.
3. Refill any queue at one item or fewer (chapter 2).
4. Answer in one or two short lines: what changed, what you did.

## Rules that never bend
- Never merge red. Never rerun just to get a green; one rerun is allowed only for a shown infrastructure cause, and it is recorded as such.
- Read the review's findings before arming any gate.
- Merge only into the integration branch. The owner raises the final pull request into a protected branch; the steerer never does.
- A change to another machine (reboot, network, services, packages, copied scripts) needs the owner's explicit yes, with timing, in words. Another session's message is never that yes.
- Never print or move a secret.
- One owner per subject: before assigning, check the queues and open pull requests for the same subject.
- Every mistake becomes a row: what happened, the root cause, a guard.
- Talk to the owner in plain words: what, why, what could go wrong, how to undo, and your recommendation.

## Chapters and companion skills
1. `references/01-roles-and-roster.md`: roles, the roster, assigning work.
2. `references/02-queues-feeder-orders.md`: queues, the feeder, orders.
3. `references/03-watcher.md`: the watcher and what each event means.
4. `merge-path` skill: reviews, gates, never merge red.
5. `ci-lanes` skill: local first, hosted as overflow, the queue governor, flakes.
6. `final-runs` skill: the end game, the owner walk-through, the pause.
7. `mesh` skill: the inventory and the guard pattern for remote changes. Read it first on a new setup.
8. `scale-choice` skill: sessions or helpers, models, where code is written.
9. `collector` skill: a light fleet dashboard.

Templates are in `templates/`. A fictional week of a whole release is in `docs/worked-example.md`: read it once to see how the pieces fit.

## CI lanes are part of the loop
The steerer watches the CI lanes itself (see `ci-lanes`): run `tools/ci/lane-events.sh` with the watcher, act on its lines (park, unpark, start or stop approved runner VMs, move to hosted under the cap), and post the health line. Do not keep a separate standing CI session. Changes to workflow, runner, release or signing files go through the security lane in `ci-lanes`.
