# A worked example: one week of a release

> **FICTIONAL.** Every name, machine, number and event below is made up to show how the skills fit together. Nothing here describes a real setup.

## The people and machines

**Ada** is a solo builder shipping version 1.0 of a small file-sync tool. She calls herself "the owner" in the skills. Her mesh (`templates/mesh.example.yaml`):

| Host | What it is | Rule |
|---|---|---|
| `laptop` | her daily machine, where the steerer lives | hers to manage |
| `attic` | a Linux server in the attic: two runner slots for each of Linux x64 and Linux arm, plus two builder sessions | change needs her yes, with timing |
| `closet` | a Windows box in the closet: two Windows runner slots | change needs her yes, with timing |
| `cloud-vm` | a small cloud machine running the staging service | change needs her yes, with timing |

All four sit on one private network; each remote host also has a second, local-network way in. Hosted CI runners are overflow, capped at 100 dollars a month (alert at 60, stop at 80).

The roster (`templates/roster.example.txt`) has ten lines: the steerer `steer`; builders `build-a` and `build-b` (laptop) and `build-c` and `build-d` (attic); reviewers `review-1` and `review-2` (the second takes security-sensitive changes on the stronger model); and three specialists: `ci-watch`, `evidence`, `closer`. Ada's rule: **all new coding goes to the laptop builders**; the attic keeps non-coding work.

## Monday: queues and the feeder

Ada sets the goal: "1.0 is done when the sync tool passes its acceptance list on all three desktop systems. Everything except my own items counts." The steerer writes the queues from that. `build-a` gets one long item (the conflict-resolution feature, a time cap of one day); `build-b` gets small docs and test items; `closer` gets "close by hand, with evidence, every issue a merge finishes".

The feeder dispatches an item whenever a session has been idle for three minutes. By lunch every builder is working and the reviewers have two requests each.

## Tuesday: a pull request through the path

`build-a` pushes its branch, opens a pull request into the **integration branch** (`release-1`, never the protected `main`), then files a review request for the exact head. `review-1` writes a verdict file: `READY at <sha>`, no findings. The steerer waits until the file is 20 seconds old, then reads it, then arms the gate. The gate checks the verdict is for the exact head, every check is green and the trial merge is clean, and merges. The steerer tells the closer, who closes the issue by hand with the pull request and the test as evidence.

### A gate held on a should-fix
Later `build-b` opens a docs-and-messages pull request. `review-2` says **READY**, but one finding is a should-fix: an error message tells the user to run a command that silently drops their other settings. The verdict says READY; the steerer **holds the gate** anyway (a wrong instruction in an error text) and orders `build-b` to fix it in one new head, with one delta review. A new head restarts CI, so the steerer asks for one head, not three. The delta comes back clean and the gate is armed.

## Wednesday: CI

### A parked leg
Three pull requests are open and the Windows lane has two slots. The queue governor parks the lowest-priority queued leg to keep only free slots plus one waiting. That pull request's gate shows a red merge-gate check, but it is a parked leg, not a failure: the steerer does nothing. When a slot frees the governor re-runs the leg and re-arms the gate. Before that, the steerer had refreshed the priority list (a stale one parked the wrong leg once; that mistake is in the log).

### An infrastructure failure, one rerun
A different leg fails in 70 seconds in the toolchain step: the Windows box has no temporary folder for its shell. No project code ran. `ci-watch` reads the log, writes the cause down and reruns **only that job, once**; it passes. The final report says "red once on infrastructure, cause shown, rerun passed". `ci-watch` also notes that a fix (create the folder on the Windows box) changes another machine, so it goes on Ada's list with the plain-words template; nobody touches the box.

### A flaky test that wasn't
A test about change events fails on hosted Linux in three pull requests within twenty minutes. It is not intermittent, so the steerer does not just register it. The builder finds a real race: two reads of related data that must be one snapshot. The fix merges, the failures stop, and the test is removed from the flake registry. The pull requests built before the fix keep failing once; the steerer checks heads before judging.

## Thursday: a duplicate-subject mistake

The steerer had queued two sweeps with overlapping subject matter: `build-b` "fix every user-facing text that names a command" and `build-c` "walk the first-hour flow and fix mismatches". Both fixed the same six lines, in two pull requests. The steerer closes the weaker one at once, says why, and writes the row (`templates/mistake-log.template.md`): *what:* two pull requests changed the same lines; *root cause:* sweeps queued without checking other queues and open pull requests; *guard:* grep queues and open pull requests for the subject first; one sweep, one owner; others only report findings.

## Friday: the last merge

The last code pull request merges at 14:00. The steerer posts "last PR merged", the full tip sha, and that two pull requests (a CI-speed change and an unrelated branch) are held. **Nothing merges now.**
- `evidence` starts the live runs on the tip: the real programs the tool wraps, through the real binaries, fake model, one run each. They take about two and a half hours at low load; the stages run one after another.
- `build-a` runs the full serial test run on a clean checkout of the exact sha: 4,000 tests passed, none failed, the process-kill tests skipped by name.
- `ci-watch` watches the tip's CI run, which nobody can cancel.

### A merge during the live runs
The integration branch lacks one commit from `main` (a staging check, from weeks ago), and a merge of `main` into the branch conflicts in one docs paragraph. `build-b` prepared the sync locally, resolved the conflict (the newer text wins, the staging check keeps its own paragraph), and opened a pull request with a file-by-file description. It touches only a workflow file and two docs files, no source. `review-2` says READY and `ci-watch` gives a workflow security review: safe, with one correction to the description. Because the live runs use built binaries and their end check classifies a moved tip by file list, the steerer lets it merge during the run. The run ends "tip moved by a docs and workflow merge, source unchanged, evidence stands".

### Why not parallelize the runs
A parallel chain would save perhaps 20 minutes, but the stages share a worktree, a build folder and fixed ports, and the load-sensitive stages fail under heavy load. Not worth a false failure.

## Friday evening: the final-runs evening
All three evidence kinds come back green. `closer` updates the close-out comment and the central page: what shipped, what was cut and why, known limits, the evidence list with shas and where the logs are, and what waits on Ada.

## The owner walk-through
The steerer walks Ada through her items **one at a time, in plain words** (`templates/owner-ask.template.md`). The first is the missing temporary folder on the Windows box:
- *What it is:* a Windows CI box needs one empty folder created, because a build tool expects it.
- *Why it needs you:* it changes another machine.
- *Recommendation:* yes, now. It takes a minute, and without it one leg in forty fails.
- *What could go wrong:* nothing realistic; a wrong path could be created.
- *How it is undone:* delete the folder.
- *What follows:* the steerer re-runs the one leg that failed.

Ada says yes in words; the steerer does it and reports. The next item (the licence for the release) follows, and so on.

## The pause and the hand-over
The steerer prepares the final pull request text, syncs the protected branch into the integration branch, and tells Ada: "Raise the pull request from `release-1` into `main` when you are ready; I do not open or merge it." Then it **pauses the fleet**: queues emptied, a one-line message to each session saying it is paused and what to do on resume (its local branches, what is parked), the watcher stopped. The steerer stays up until Ada confirms she has what she needs.

## What to take from it
- The steerer never merged red, never reran to get green and never touched another machine without her yes.
- Every held gate, parked leg and rerun had a stated cause.
- One mistake produced one guard.
- Ada spent her time on four decisions, not on watching sessions.
