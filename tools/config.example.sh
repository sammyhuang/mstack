# mstack tools: configuration. Copy to config.sh (git-ignored) or point MSTACK_CONFIG at your own file.
# Every tool sources this file. Nothing real belongs in the example: keep your real names in your copy.

# --- the repository the fleet works on
MS_REPO="example-owner/example-repo"        # GitHub slug
MS_INTEGRATION_BRANCH="integration"          # the branch pull requests merge into (never a protected branch)
MS_REPO_DIR="$HOME/work/example-repo"       # a local clone the watcher may fetch (read-only use)
MS_CI_WORKFLOW="CI"                          # name of the CI workflow whose runs the gate and reaper read
MS_STEERER="steerer-1"                       # the steerer's own session name

# --- private state (a directory only you can read: queues, clocks, locks, pid files)
MS_STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/mstack"
MS_QUEUE_DIR="$MS_STATE_DIR/queues"          # <session>.q (one item per line), <session>.last, <session>.done
MS_ROSTER="$MS_STATE_DIR/roster.txt"         # name|host|kind|role   (see roster.example.txt)

# --- hosts: the steerer runs on MS_LOCAL_HOST; any other host is reached with ms_ssh
MS_LOCAL_HOST="host-a"
MS_SSH_TARGET_HOST_B="your-user@host-b"       # user@address of the other host (a name from your ssh config works too)
MS_REMOTE_PATH="/usr/local/bin:/opt/homebrew/bin"   # PATH prefix set in remote shells so tmux is found (the collector also reads this variable)
ms_ssh() {                                    # usage: ms_ssh HOST 'remote command'   (reads stdin and passes it on)
  case "$1" in
    host-b) ssh -o ConnectTimeout=6 -o BatchMode=yes -o ServerAliveInterval=10 -o ServerAliveCountMax=3 -i ~/.ssh/id_example "$MS_SSH_TARGET_HOST_B" "$2" ;;
    *) echo "ms_ssh: unknown host $1" >&2; return 1 ;;
  esac
}

# --- reviews: each reviewer has a queue directory (pending) and a done directory; verdicts are lines
#     "<reviewer> review (<40-char head sha>): READY" or "... BLOCKING" inside the done files
MS_REVIEW_ROOT="$HOME/reviews"                          # holds pending*/ and done/
MS_REVIEWERS="reviewer-1:pending reviewer-2:pending2"    # name:queue-dir-under-root, strongest reviewer first
MS_STRONG_REVIEWER="reviewer-1"                          # gets requests marked "Security: yes"
MS_REVIEWER_RE="[A-Za-z0-9-]+"                           # shape of a reviewer name in a verdict line
MS_REVIEW_DONE_DIRS="$MS_REVIEW_ROOT/done"               # space separated; local directories
MS_REVIEW_REMOTE_DONE=""                                 # space separated "host:/path/to/done" for other hosts

# --- feeder timing (seconds or minutes as named)
MS_IDLE_MIN=3          # minutes idle before a queue item is sent
MS_IDLE_MIN_BG=4       # the same, when the session has background tasks
MS_DISPATCH_GAP=240    # seconds between two items to the same session
MS_FEED_SECS=40        # how often the feeder looks at the panes
MS_ORDER_WRAPPER="%s NEXT ITEM (auto-dispatch: your turn is idle; %s more queued after this one): %s

Rules: push the branch BEFORE writing any review request; do NOT merge the tip into a PR branch unless it conflicts (every new head restarts CI and needs a new review); reply in ONE line when done or blocked; never wait on the owner; if this item is already done or cut, say so and take the next thing on your list."

# --- gates and CI
MS_GATE_POLL=60                    # seconds between gate checks
MS_FLAKE_JOB_RE='test'                     # CI jobs whose logs hold per-test failure lines (a failed job that does not match is never auto-rerun)
MS_FLAKE_LOG_RE='^[0-9TZ:.-]+ test [A-Za-z0-9_:]+ \.\.\. FAILED'   # one failing test per line; the 3rd word is the test name (Rust test output)
MS_FLAKE_REGISTRY="$MS_STATE_DIR/known-flakes.txt"       # test | tracking issue | note
MS_LANE_JOB_RE='build and test \(windows'                # job names of the scarce CI lane the governor controls (empty = no governor)
MS_LANE_CAP=2                                            # runners in that lane
MS_LANE_PRIORITY="$MS_STATE_DIR/lane-priority.txt"       # branch names, most important first
MS_RUNNER_OFFLINE_RE=""                                  # runner-name pattern whose offline state is an alert (empty = none)

# --- hosted-runner spend (rates in dollars per minute)
MS_SPEND_SINCE="2026-01-01T00:00:00Z"
MS_RATE_WINDOWS="0.016"; MS_RATE_LINUX="0.008"; MS_RATE_MACOS="0.08"
MS_SPEND_ALERT=80; MS_SPEND_STOP=120                     # dollars: alert, and stop moving jobs to hosted

# --- watcher
MS_LOAD_WARN=40        # 5-minute load average that raises an alert
MS_WATCH_SECS=60       # seconds between checks
MS_IDLE_ALERT_MIN=15   # minutes a session may sit idle with work waiting before the watcher says so
MS_IGNORE_BRANCHES="$MS_STATE_DIR/ignore-branches.txt"   # branches that need no pull request
