# Mistake log

One row per mistake. A mistake without a guard will happen again.

| Date | What happened | Root cause | Guard |
|---|---|---|---|
| YYYY-MM-DD | One sentence, facts only | Why it was possible, not who | A check, a rule or a script that stops it next time |

Example (FICTIONAL):

| 2026-01-05 | Two builders both fixed the same wrong command names in two PRs | The steerer queued overlapping sweeps without looking at the other queue or the open PRs | Before queueing a sweep, grep the other queues and open PRs for the same subject; one sweep, one owner |
