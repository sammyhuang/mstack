---
name: scale-choice
description: Decide how to scale AI work: long-lived sessions that own subjects versus short-lived helpers, which model each role uses, and which host writes code. Use when planning how many workers a project needs, when a task could be a helper or a session, or when the owner sets or changes the model or placement policy.
---

# Choosing the unit of scale

## Sessions or short-lived helpers
**A session** is long-lived, owns a subject, keeps its context, can be placed on a chosen host, and can be steered through a queue and orders. **A helper** (a sub-agent or fork) lives inside one session for one bounded task, starts with a fresh or inherited context, and returns a report.

| | Session | Helper |
|---|---|---|
| Continuity | keeps what it learned across items | none, or a copy of its parent's context |
| Placement | on any host in the mesh | on its parent's host |
| Visible to the steerer | yes: queue, pane, status | no, until it reports |
| Cost | steady; grows with its context | burst; a fork carries the parent's context |
| Good for | a subject that needs memory (a feature area, evidence runs, closing) | a bounded read-only or parallel task (a search, a review pass, a draft) |
| Risk | stale context, one long turn hiding trouble | its mistakes return in a confident voice; the parent cannot watch it |

**Recommended mix:** sessions for owners of subjects and for anything that must run on a particular host; helpers for short, bounded or parallel work inside a session. When in doubt do the small thing yourself instead of spawning anything. A fork inherits its parent's full context, so a fork of a very large session is expensive: prefer a fresh helper with a short, complete brief.

## Models
The owner sets the policy; the steerer follows it and does not change a model on its own. A common pattern: a default model for routine work, a stronger one for complex coding and for adversarial reviews, the strongest for security-sensitive reviews and audits, and a different vendor's model for a second opinion. A reviewer is always a fresh pair of eyes, never the author. Put the policy in the mesh file and the roster.

## Where code gets written
The owner chooses which host writes code. If they say one host, only sessions there get coding items; the others keep non-coding work. Changing the rule is the owner's decision, and queued coding items move with it. Work already in flight is finished, not moved, unless it is cheap to hand over.

## Sizing the team
The limit is rarely how many sessions you can start. It is: CI slots, machine load, review capacity, and the steerer's own attention (each session adds events to read). Start with fewer sessions than you think, keep reviewers busy, and add a builder only when review and CI can absorb its output.
