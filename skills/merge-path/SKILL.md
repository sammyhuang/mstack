---
name: merge-path
description: Move code from a builder's pushed branch to the integration branch safely: independent review at the exact head, read the findings before arming an automatic gate, never merge red, never rerun just to get green, handle parked and flaky CI, and close issues with evidence. Use whenever pull requests flow through reviews and CI, with or without a team of AI sessions.
---

# The merge path

## The flow
1. The builder **pushes** the branch, then opens a pull request into the integration branch (never the protected one).
2. The builder files a **review request** after the push (never before), naming the exact head.
3. A reviewer writes a **verdict file** whose first line names the exact 40-character head and says READY or BLOCKING, followed by findings: Blocking, Should-fix, Nits.
4. The steerer **reads the findings**, then arms a **gate** for that head.
5. The gate merges only when: the verdict is READY at the exact head, every check is green, the trial merge with the tip is clean, and no newer head exists. Any red check ends the gate; nothing is rerun to turn it green.
6. After a merge the steerer closes finished issues by hand, with evidence.

## Reading the findings (the step that is skipped, and shouldn't be)
- Blocking: do not arm. Order the fix.
- **Should-fix on a false claim, a wrong instruction in an error text, or a privacy or security statement: hold the gate** and order the fix, even if the verdict says READY. A READY with such a finding is a trap.
- Nits: record them for the builder's next change unless they make the text wrong; a new head costs a full CI run and a new review.
- A verdict can be revised seconds after it appears: arm only after it has settled.

## One head, one review
Every new head restarts CI and needs its own review. So:
- Do not merge the tip into a branch unless it conflicts, or unless a fix you need is only in the tip.
- Order one pushed head per round of findings, not a trickle of commits.
- Small docs and test PRs can be batched by the builder.

## Special cases
- **Credential, pairing or cryptography changes** are updated to the tip and proven again before merging.
- **Workflow changes** also get a workflow security review (triggers, permissions, secrets, pinned actions, fork behaviour).
- **Parked CI legs**: if a queue governor cancels waiting legs to save slots, the merge-gate check goes red while parked. It is not a failure; the gate rearms when the leg runs.
- **Flaky tests** live in a registry with an issue each. When only registered flakes failed, one automatic rerun is allowed; a second failure at the same head is real. Find out first whether the head predates the fix.
- **Infrastructure failures** (a download timeout, a missing temp folder on a runner) get one rerun of only the failed job, with the cause written down.
- **A red tip** is fixed forward: cause first, then a small fix PR.
- **Duplicates**: if two PRs change the same lines, close the weaker one at once and say why.

## After the merge
Close each finished issue by hand with the PR, the commit and the test as evidence. Tell the owner each time a PR merged while behind the tip. Record any mistake as a row with its guard.
