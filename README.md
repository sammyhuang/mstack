# mstack

**m = meshing.** A set of skills and small tools for a solo or home-based builder who wants to mesh everything they already own into one working team: their own Linux servers as hosts, a trusted private network (Tailscale) with SSH keys, local CI runners with occasional hosted runners as overflow, and a handful of AI sessions that build, review and ship together.

Status: planning. Nothing here is finished.

## Planned skills

| Skill | Purpose |
|---|---|
| `mesh` | The inventory of what you own and how it is reachable; which machines may be changed without asking; caps and budgets |
| `steering` | One session steers the others: roles, roster, queues, orders, the watcher, asking the human in plain words, the mistake log |
| `merge-path` | Reviews, gates, "read the findings first", never merge red |
| `ci-lanes` | Local runners first, hosted runners as overflow, queue governor, spend caps, flake registry |
| `final-runs` | Evidence, hand-over, walk-through, pausing the fleet |
| `collector` | A light dashboard of sessions and CI lanes |
| `scale-choice` | Sessions or short-lived helpers; model policy |

## Rule: nothing private in this repo

No real hostnames, IP addresses, key names or paths, emails, account names or project names. Examples use made-up names. Your real setup lives in a local, git-ignored `local/` folder. A secret scan runs before every commit.
