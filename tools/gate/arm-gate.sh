#!/bin/bash
# usage: arm-gate.sh PR FULL_SHA VERDICT_FILE   start (or restart) the merge gate for one PR, detached from this shell.
# One pid file per PR: restarting stops exactly the old gate of that PR, never anything else.
D=$(dirname "$0"); . "$D/../lib/common.sh"; ms_load_config || exit 2
pr=$1; sha=$2; vf=$3
case "$pr" in ''|*[!0-9]*) echo "PR must be a number"; exit 1;; esac
[ ${#sha} -eq 40 ] && [ -f "$vf" ] || { echo "usage: arm-gate.sh PR FULL_SHA VERDICT_FILE"; exit 1; }
G="$MS_STATE_DIR/gates"; mkdir -p "$G"
old=$(cut -d' ' -f1 "$G/$pr.pid" 2>/dev/null)
if [ -n "$old" ] && kill -0 "$old" 2>/dev/null && ps -p "$old" -o args= | grep -q "safe-merge.sh $pr "; then kill "$old" 2>/dev/null; fi
ms_detach "$G/$pr.log" "$D/safe-merge.sh" "$pr" "$sha" "$vf"
echo "$MS_DETACHED_PID $sha" > "$G/$pr.pid"
echo "$sha $vf" > "$G/$pr.args"      # lets the governor and the flake rerun re-arm exactly this gate
echo "gate armed for PR $pr at ${sha:0:8} (log $G/$pr.log)"
