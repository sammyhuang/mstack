# mstack

**m = meshing.** A set of skills and small tools for a solo or home-based builder who wants to mesh everything they already own into one working team: their own Linux servers as hosts, a trusted private network (for example Tailscale or WireGuard) with SSH keys, local CI runners with occasional hosted runners as overflow, and a handful of AI sessions that build, review and ship together.

Status: early release. Tested offline with fakes (`tools/tests/run-all.sh`); used in real work by its author only. The pane parsing in the collector targets one specific terminal UI and is best-effort.

## Skills

| Skill | Purpose |
|---|---|
| `mesh` | The inventory of what you own and how it is reachable; which machines may be changed without asking; caps and budgets; the guard pattern for remote changes |
| `steering` | The entry skill. One session steers the others: roles, roster, queues, orders, the watcher, asking the human in plain words, the mistake log |
| `merge-path` | Reviews, gates, "read the findings first", never merge red |
| `ci-lanes` | Local runners first, hosted runners as overflow, queue governor, spend caps, flake registry |
| `final-runs` | Evidence, hand-over, walk-through, pausing the fleet |
| `collector` | A light dashboard of sessions and CI lanes (code in `tools/collector/`) |
| `scale-choice` | Sessions or short-lived helpers; model policy; where code is written |
| `milestone-done` | Close a phase: verify, hand-check and close issues, retire sessions, clean worktrees safely, size the next phase |

Also: `templates/` (roster, mesh inventory, queue items, mistake log, owner ask) and `docs/worked-example.md` (a fictional week of a release, start here to see how the pieces fit).

## Rule: nothing private in this repo

No real hostnames, IP addresses, key names or paths, emails, account names or project names. Examples use made-up names. Your real setup lives in a local, git-ignored `local/` folder. A secret scan runs before every commit.

## License

Apache License 2.0. See [LICENSE](LICENSE).
