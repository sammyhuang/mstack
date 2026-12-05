---
name: ci-lanes
description: Run CI on your own machines first and use hosted runners only as overflow, with a spend cap, a queue governor that keeps only the useful waiting jobs, a registry of known flaky tests, and rules for reading a red check (cause first, one documented rerun for infrastructure). Use when CI queues are slow, a runner pool is overloaded, hosted spend rises, or a check fails and you must decide what it means.
---

# CI lanes

CI is a set of **lanes**, one per operating system or architecture (for example Linux x64, Linux arm, Windows, macOS). Each lane has runners on your own machines, and optionally a hosted fallback that costs money.

## Local first, hosted as overflow
- Local runners are free per run but limited in slots and share their machine with other work. Hosted runners are elastic but metered.
- Move a lane to hosted only when local is blocked (queue wait above a threshold, runners offline, machine overloaded). Move it back when local recovers.
- Set a **monthly cap** with two thresholds in the mesh file: an *alert* (tell the owner) and a *stop* (no more moving work to hosted). Read the spend from a cached value that refreshes in a detached job: a spend query that walks hundreds of runs must never run inside the watcher loop.
- A lane whose hosted version is known to fail for a reason you cannot fix yet is marked "hosted blocked" so the balancer does not send work there.

## The queue governor (for a scarce lane)
When a lane has few slots (two Windows runners, say), the forge hands queued jobs to runners in no useful order.
- Keep only *free slots + 1* jobs waiting. Cancel the rest on purpose: this is **parking**.
- Choose which stay by a **priority list** (a plain file of branch names, most valuable first). Refresh it whenever pull requests open or merge; a stale list parks the wrong job.
- **Unpark** (re-run) a parked job when a slot frees, and re-arm the merge gate for that pull request. A parked leg turns the merge-gate check red; that is not a failure.
- **Drop stale heads.** Do not unpark a run whose head is no longer the pull request's head, or a run for a closed pull request.
- Push runs on the integration branch consume slots too; count them. If they dominate, propose holding the integration branch's run for that lane while pull request legs are queued, with a floor (at least once every few hours).

## Flaky tests
- A registry file lists each known flaky test with its issue number. A flaky test that fails on most hosted runs is not "intermittent": find the real cause (it can be a product race the test is correctly catching).
- If only registered flaky tests failed, allow **one** automatic rerun. A second failure at the same head is real.
- Check whether the head predates the fix before judging: a branch built before the fix will keep failing.
- Remove a test from the registry when its fix merges.

## Infrastructure failures
A failure before any project code ran (a download timeout, a missing temp folder on a runner, a full disk) is infrastructure. Write down the cause, rerun **only the failed job**, once, record "red once on infrastructure, cause shown, rerun result". A runner that fails the same way twice gets looked at by the owner (this is a change to another machine: see `mesh`).

## Machine load
- A machine that hosts both runners and AI sessions can be overloaded by simultaneous heavy legs. Alert at a high load (for example over 40 five-minute load) and at swap near full.
- Levers, cheapest first: limit build parallelism in local sessions, stagger heavy job types, remove a runner label (so fewer legs land there), stop a runner VM that is not needed. Keep an undo note for each label or VM change.
- Do not add a runner label to relieve a queue without reading the machine's load first.

## Reading a red check (cause first)
1. Open the failed job's log and find the first failure line.
2. Classify: registered flaky test; infrastructure; a head built before a fix; a parked leg; a real failure.
3. Real failure: fix forward in a small pull request (see `merge-path`). Never rerun to turn it green.
4. Say the class in your one-line report, with the job and runner.
