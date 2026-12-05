#!/bin/bash
# the stale-run rules: only runs that are provably useless are cancelled
. "$(dirname "$0")/lib.sh"
reap() { echo "$1" | python3 "$T_ROOT/ci/stale-runs.py" | tr '\n' ';'; }
N=1000000; P='[{"branch":"b1","head":"h1","state":"OPEN"},{"branch":"b2","head":"h2","state":"CLOSED"}]'
run() { printf '{"id":%s,"event":"%s","branch":"%s","sha":"%s","created":%s,"status":"%s"}' "$1" "$2" "$3" "$4" "$5" "${6:-queued}"; }
inp() { echo "{\"now\":$N,\"tip\":\"tip\",\"phase\":\"integration\",\"prs\":$P,\"runs\":[$1]}"; }
eq "a push run for an old tip is cancelled" "1;" "$(reap "$(inp "$(run 1 push integration old $((N-600)))")")"
eq "a push run for the current tip stays" "" "$(reap "$(inp "$(run 1 push integration tip $((N-600)))")")"
eq "a run younger than 3 minutes is never cancelled" "" "$(reap "$(inp "$(run 1 push integration old $((N-100)))")")"
eq "a PR run for a moved head is cancelled" "1;" "$(reap "$(inp "$(run 1 pull_request b1 oldhead $((N-600)))")")"
eq "a PR run for the current head stays" "" "$(reap "$(inp "$(run 1 pull_request b1 h1 $((N-600)))")")"
eq "a PR run of a closed PR is cancelled" "1;" "$(reap "$(inp "$(run 1 pull_request b2 h2 $((N-600)))")")"
eq "a PR run of an unknown PR is KEPT, never cancelled on a guess" "" "$(reap "$(inp "$(run 1 pull_request nope xx $((N-600)))")")"
eq "a finished run is ignored" "" "$(reap "$(inp "$(run 1 push integration old $((N-600)) completed)")")"
finish reaper
