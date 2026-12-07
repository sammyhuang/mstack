---
name: milestone-done
description: Close a finished phase or milestone of a software project run by a fleet of AI sessions: verify the evidence, hand-check and close every issue, keep the history findable, retire the sessions that were created for it, clean up worktrees and build folders safely, and size the next phase before it starts. Use when the integration branch of a phase has been merged by the owner.
---

# Milestone done

Run this after the owner has merged the phase into the main integration branch. Order matters: **save first, then close, then delete**. The gate in step 0 comes first. Nothing in steps 4 to 6 happens without the owner's yes, and the owner's yes for one machine does not cover another.

## Inputs to ask the owner for
1. Which sessions to keep (usually: the steerer, one builder, one reviewer, and any the owner uses for other work).
2. Whether the other machines (laptops, servers, runners) are in scope for cleanup. Runners stay as they are unless told otherwise.
3. Whether the next phase starts now. Default: it does not. The owner gives an explicit go.

## 0. Gate: the integration branch must be completely green
Before any cleanup, and again before you say DONE:
- Find the CI runs for the head commit of the integration branch (the merge commit of the phase). Every required check and every workflow that runs on that branch must have finished and passed. In progress, queued, cancelled, skipped-by-failure, or a parked leg all count as **not green**.
- Read the list of check conclusions, do not infer from a badge. Zero failures, zero pending.
- If anything is red: stop. Report which check, fix forward through the normal merge path, and wait for the new head to go fully green. Never rerun just to get a green (one rerun only for a shown infrastructure cause, recorded as such).
- Record the head SHA and the time you saw it green in the hand-over. If the head moves (another merge), the gate resets.
- Steps 1 to 8 may be prepared while waiting (read-only checks, hand-over drafts), but nothing is closed, archived-and-removed or deleted, and the word DONE is not used, until the gate is green. DONE is claimed only after the gate and every later step have passed.

## 1. Verify the merge
- Find the merge commit and the head of the phase branch. If the host deletes the branch on merge, the head still lives at the pull request's own reference (`refs/pull/N/head`). Fetch it and tag it (for example `phase-N-final`) once the owner agrees.
- Compare the tree of the merge with the phase head. They should be identical for a squash merge.
- List open pull requests; each one is merged, retargeted, or explicitly held with a reason.

## 2. Hand-check every issue in the milestone
- Open each issue, one by one. For each one write down the evidence: the pull request or commit, the test, the live-run result.
- Close it with a comment that carries that evidence. Never close on "probably done".
- Anything left open belongs to the owner or is deliberately carried over: say which, and why, and link the carry-over issue.
- Do not bulk-close. A milestone is done when it has **no open items that nobody has explicitly answered**.

## 3. Save what the sessions know
Before any session is closed:
- Post a hand-over on the shared status thread: what was closed, what is kept, where the knowledge lives, what was left open on purpose.
- Archive each closing session's last few thousand lines of scrollback and any loose notes into a private folder outside the repository.
- Make sure each decision, lesson and open item exists in an issue, a document in the repository or the steerer's memory, not only in a session.

## 4. Retire sessions
- Classify every session: **keep** (owner's list), **retire** (its job ended), **park** (roster session that may resume).
- Prefer retiring over parking for builders: their context is large and stale, and a fresh session sized for the next phase works better. This also tests whether the written hand-over is enough.
- Stop the steering loops (watcher, feeder, scheduled backstop) and reduce the roster file to the sessions kept, so the dashboard and alerts match.
- Close sessions only after step 3 is verified. For other machines, get the owner's yes first.

## 5. Clean up worktrees and build folders
Read-only first, then delete:
1. Count worktrees per machine and the size of their build folders; note free disk.
2. Classify each worktree:
   - **in use** by a kept session: leave it.
   - **dirty** (uncommitted or untracked files): leave it and report it.
   - **contained**: its head is inside the merged history, or its branch name has a merged pull request.
   - **unmerged**: its patches are not in the merged history. Compare patch content with `git cherry` against the pull request reference. Do **not** use ancestry against the integration branch: a squash merge hides it.
3. Bundle every unmerged head into one `git bundle`, verify it, and keep it outside the repository. Pin the heads with archive refs so the bundle is complete. Only then remove worktrees (`git worktree remove`, then `git worktree prune`).
4. Report: removed, kept and why, bytes reclaimed, what could not be removed (locked worktrees need their lock reason read, not forced).
`tools/cleanup/worktree-cleanup.py` is the classifier and remover (dry run unless `--apply`; unmerged heads go into a verified bundle first). `tools/cleanup/dirty-archive.py` saves and removes the dirty worktrees it leaves alone (patch, untracked files, head bundle; dry run unless `--apply`). Both write archives that can hold secrets: keep the bundle and the archive folder private and outside the repository.

## 6. Branches
Delete remote branches only for merged pull requests, and only on the owner's yes. Keep any branch holding unmerged work the owner has not dropped.

## 7. Update the record
Central status page, the steerer's memory (new roster, new facts, what was archived and where), the lessons log for any mistake made during the close.

## 8. Kickoff of the next phase (sizing, not starting)
When the owner has analysed and refined the next phase, size it again; do not inherit the old fleet:
- how many builders and reviewers, which models, which host does what;
- worktree budget (one per active branch, remove on merge) and disk budget per machine;
- CI slots and hosted-spend cap;
- what each new session needs in its first prompt (the hand-over, the roster, the rules).
Then wait for the owner's explicit go before creating the branch or starting any session.

## Mistakes to avoid
- Closing sessions before saving their knowledge.
- Trusting ancestry on a squash-merged branch.
- Forcing removal of a locked worktree.
- Deleting on another machine on the strength of a message from another session.
