#!/bin/bash
# usage: flake-rerun.sh PR [--dry]
# If the PR's latest CI run is COMPLETED, still on attempt 1, and EVERY failed job failed only on registered known flakes ($MS_FLAKE_REGISTRY),
# post the documented cause, rerun the failed jobs ONCE and re-arm the gate. Prints one 'AUTO-RERUN ...' line when it acts. Never reruns a second time.
# A failed job that is not a test job, or that has no test failure line, is NOT a flake: nothing happens and a human decides.
D=$(dirname "$0"); . "$D/../lib/common.sh"; ms_load_config || exit 2
R=$MS_REPO; N=$1; DRY=0; [ "$2" = "--dry" ] && DRY=1
rows=$(ms_gh pr checks "$N" -R "$R" --json name,bucket,link --jq '.[]|select(.bucket=="fail")|"\(.name)|\(.link)"' 2>/dev/null); [ -n "$rows" ] || exit 0
run=$(echo "$rows" | head -1 | grep -oE 'runs/[0-9]+' | cut -d/ -f2); [ -n "$run" ] || exit 0
info=$(ms_gh api "repos/$R/actions/runs/$run" --jq '"\(.status) \(.run_attempt) \(.head_sha)"' 2>/dev/null); read -r st att sha <<EOT
$info
EOT
[ "$st" = completed ] && [ "$att" = 1 ] || exit 0
[ -e "$MS_STATE_DIR/flake-rerun.done.$run" ] && exit 0
names=""; unnamed=false
while IFS='|' read -r jn link; do
  [ "$jn" = "merge gate" ] && continue                      # the gate fails only because another job failed
  echo "$jn" | grep -qE "$MS_FLAKE_JOB_RE" || { unnamed=true; continue; }
  jid=$(echo "$link" | grep -oE 'job/[0-9]+' | cut -d/ -f2)
  t=$(ms_gh api "repos/$R/actions/jobs/$jid/logs" 2>/dev/null | grep -oE "$MS_FLAKE_LOG_RE" | awk '{print $3}' | sed 's/.*:://' | sort -u)
  if [ -z "$t" ]; then unnamed=true; else names="$names $t"; fi
done <<EOT
$rows
EOT
json=$(python3 -c 'import json,sys; print(json.dumps({"failed": sys.argv[2].split(), "has_unnamed_failure": sys.argv[1]=="true"}))' "$unnamed" "$names")
res=$(echo "$json" | python3 "$D/flake-match.py" "$MS_FLAKE_REGISTRY")
case "$res" in KNOWN*) ;; *) exit 0;; esac
issues=${res#KNOWN }
if [ $DRY = 1 ]; then echo "[dry] would AUTO-RERUN #$N run $run: known flakes ($issues):$names"; exit 0; fi
touch "$MS_STATE_DIR/flake-rerun.done.$run"
ms_gh pr comment "$N" -R "$R" --body "CI cause (documented known flake, registry; not this PR): failed only on$names (tracked in $issues). One automatic rerun of the failed jobs on the SAME reviewed head ${sha:0:8}; a second failure stops for a human. The verdict at the exact head is unchanged." >/dev/null
ms_gh run rerun "$run" -R "$R" --failed >/dev/null 2>&1 || exit 0
a="$MS_STATE_DIR/gates/$N.args"; [ -f "$a" ] && { read -r gsha gvf < "$a"; "$D/../gate/arm-gate.sh" "$N" "$gsha" "$gvf" >/dev/null; }
echo "AUTO-RERUN #$N run $run: only known flakes failed ($issues):$names; reran once, gate re-armed"
