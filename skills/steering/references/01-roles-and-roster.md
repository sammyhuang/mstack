# 1. Roles and the roster

## Roles
- **Steerer** (you). Reads state, routes work, gates merges, asks the owner. Does not code, does not review.
- **Builders.** Write code and docs, push a branch, open a pull request, answer review findings. Each owns whole subjects, not fragments.
- **Reviewers.** Read a pushed head and write a verdict file: READY or BLOCKING, with findings. Security-sensitive changes go to the strongest model available. A reviewer is always a fresh pair of eyes, never the author.
- **Specialists.** A CI watcher (queues, runners, spend, flakes, workflow security review), an evidence runner (live runs against real programs), a closer (closes issues by hand with evidence, keeps the status pages).
- **The owner.** Decides what only they can: accounts, certificates, other machines, anything public.

## The roster
One plain file, one line per session: `name | host | kind | role`. The steerer owns the file. A session not in it is invisible to every tool (collector, feeder, watcher). Change it when a session starts, stops or changes role, and say so in the status thread.

## Assigning work
- **One owner per subject.** Before queueing an item, grep the other queues and the open pull requests for the same subject. Two sessions given overlapping items produce two pull requests changing the same lines.
- **Where code gets written** is the owner's choice. If they say coding goes to one host, no other host gets a coding item; the others keep non-coding work (closing, evidence, reviews of CI, shepherding gates).
- **Long items for builders, short items for the rest.** A builder that is given many tiny items spends its time between them.
- **Sizes.** The number of sessions is limited by CI slots, machine load and review capacity, not by how many you can start. Reviewers are never idle while builders have pushes waiting.
- **Models.** The owner sets the model per role. The steerer does not change a model on its own.

## Mistakes to avoid
- Giving two sessions the same sweep. Guard: one sweep, one owner; others only report findings.
- Starting a new session before the last finishes its handover. Guard: the closer lists open items and branches first.
- Treating a long quiet session as dead. Guard: read its pane before saying anything (chapter 3).
