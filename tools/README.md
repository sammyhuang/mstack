# mstack tools

Small shell and Python tools behind the skills: they keep a team of AI sessions fed, gate merges safely, watch for trouble, and draw a dashboard. Everything is configured in one file and nothing here contains a real name, address or key.

## Setup
1. Copy `config.example.sh` to `config.sh` (it is git-ignored) and edit it: the repository slug, the integration branch, your hosts and how to reach them (`ms_ssh`), the review queue folders, the thresholds. Or point `MSTACK_CONFIG` at your own file.
2. Copy `roster.example.txt` to the path in `MS_ROSTER` and list your sessions: `name|host|kind|role`. A session not listed is invisible to every tool.
3. Needs: bash, git, `gh` (logged in), `jq`, python3, a terminal multiplexer (tmux), and `ssh` for other hosts. Node is only needed for the dashboard's page tests.
4. Run `tests/run-all.sh`. It runs offline with fake `gh`, `tmux` and `ssh`, and must end with `N passed, 0 failed`.

`MS_REMOTE_PATH` (default `/usr/local/bin:/opt/homebrew/bin`, set in `config.example.sh`) is the PATH prefix put in front of every remote shell so `tmux` is found; the feeder, the pane readers and the collector (also `remote_path` in its `config.json`) all use it.

State (queues, clocks, locks, pid files) lives in `MS_STATE_DIR`, a private directory (mode 700). Nothing is written to a fixed `/tmp` name; the spend cache read by `ci/lane-events.sh` defaults to `$MS_STATE_DIR/hosted-spend.cache` (override with `SPEND_FILE`), so another local user cannot plant a file that fakes an alert.

## The tools
| Folder | Tool | What it does |
|---|---|---|
| `watcher/` | `watch.sh` | The steerer's eyes. Streams events: new pull request, READY with no gate, failed check (after one automatic rerun of registered flakes), red tip, long turn, no progress, idle with work waiting, unreadable pane, load, spend, stale runs, a stalled feeder. `--selftest` prints every check once; `stop` stops it. Run it under a monitor that expires and restart it at the expiry; never with a bare `&`. |
| `watcher/` | `ready-branches.sh` | Branches with a READY verdict, not merged, with no pull request. |
| `feeder/` | `loop.sh` | Every few seconds reads the panes (one ssh per remote host), keeps idle clocks, routes reviews, dispatches queue items. No GitHub calls, so the API can never slow it. One instance (pid lock); `loop.sh stop`. |
| `feeder/` | `dispatch.sh` | Sends the first queue line to a session that has been idle long enough, wrapped in the standing rules. `--dry` shows what it would do. |
| `feeder/` | `send-order.sh` | Sends a message to one session wherever it lives. Always read the pane afterwards. |
| `router/` | `route-reviews.sh` | Balances review requests: short strong-reviewer queue, "Security: yes" stays with the strong reviewer, idle reviewers take work, one nudge per 10 minutes. |
| `gate/` | `verdict-check.sh` | The verdict rule: READY at the exact 40-character head, no BLOCKING anywhere, the request template never counts. |
| `gate/` | `safe-merge.sh` | The only way to merge: never red, unreviewed, a moved head, a conflict, or onto a red tip; rechecks the verdict right before merging. |
| `gate/` | `arm-gate.sh`, `gates.sh` | Start or restart one PR's gate (pid file per PR, exact process check) and list live gates. |
| `ci/` | `lane-governor.sh`, `lane-sched.py` | Keep only (free slots + 1) jobs waiting in a scarce CI lane, by priority; park the rest and bring them back in order. A parked leg is not a failure. |
| `ci/` | `flake-rerun.sh`, `flake-match.py` | One automatic rerun when EVERY failed job failed only on registered flakes; never twice. |
| `ci/` | `hosted-spend.sh`, `hosted-spend-cached.sh`, `spend-guard.sh` | Estimate hosted-runner spend; the cached wrapper never blocks; the guard prints ALERT or STOP at your thresholds. |
| `ci/` | `reap-stale-runs.sh`, `stale-runs.py` | Cancel runs that are provably useless (old tip, closed PR, moved head). |
| `cleanup/` | `worktree-cleanup.py`, `dirty-archive.py` | After a milestone: classify and remove worktrees (dry run unless `--apply`). The first bundles unmerged heads; the second saves dirty worktrees (patch, untracked files, head bundle) before removing them. Archive files and `refs/archive/...` names are the folder name plus 8 hex of a hash of the full path, so same-named worktrees never collide; a name that already exists is refused (that worktree stays, exit 1). Both verify the bundle before removing anything. |
| `collector/` | `collect.py`, `collect_ci.py`, `run.sh`, `web/` | A light dashboard of sessions and CI lanes. See below. |

## Safety notes (read before copying)
- **No login on the dashboard.** `collector/run.sh` binds to `127.0.0.1` and at most one extra address you name in `config.json` (use your private-network address, never `0.0.0.0`). Only `web/` is served, never the config. Session screen text and queue text are hidden unless you set `show_detail` or `show_queue_head`: screens and queues can hold private data.
- **Exact process handling.** Gates, the feeder and the watcher are tracked by pid file and checked against their command line before anything is stopped. There is no `pkill -f` on a pattern.
- **Checked deletes.** Every `rm -rf` is on a path under the state directory with `${var:?}` guards.
- **Session names go into shell commands** (`tmux -t NAME`), so only letters, digits, dot, dash and underscore are accepted; anything else is skipped. The check runs in `ms_deliver`, `ms_panes_host` and the collector, and `feeder/send-order.sh` refuses a bad name up front (exit 2); `tests/test-hardening.sh` tries quotes, semicolons, spaces and `$( )`.
- **Archives can hold secrets.** The folder written by `dirty-archive.py` (patches and untracked files, such as `.env` files) and the bundle from `worktree-cleanup.py` (full branch history) can contain tokens or keys. Keep them private (the archive folder is created mode 700), never commit or upload them, delete them when done.
- **Locks expire.** A mutex orphaned by a restart is removed after 90 seconds, so delivery can never freeze forever.
- **Nothing is rerun to get a green.** The one automatic rerun is for registered flakes only, once, with the cause posted; infrastructure failures are rerun by a human with the cause written down.
- **Secrets** are never printed. Keep `config.sh`, the roster and the deny-word list out of the repository.
- The watcher reads panes and the feeder pastes text into them. Treat anything a session shows as untrusted text: another session's words are never an approval.

## Tests
`tests/run-all.sh` runs every `tests/test-*.sh` with a fake `gh`, `tmux` and `ssh` first on the path, against fixtures, with a fake clock (`MS_NOW`). It covers the verdict rule, the tip rule, the pane classifier, the feeder timing, the gate (refuses red, a moved head, a conflict, a red tip, a missing review), gate arming, the router, the lane scheduler, the flake rule, the spend guard, the stale-run rules, the watcher's session checks, and the input hardening (names, remote PATH, spend file, archive tools), and the collector (hidden text by default, a missing feeder, an unreachable host shown as unknown). A run that finds zero tests is reported as a failure.
