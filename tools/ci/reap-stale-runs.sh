#!/bin/bash
# usage: reap-stale-runs.sh [--dry]   cancel provably useless CI runs (see stale-runs.py); prints "CANCELLED stale run <id>" lines.
D=$(dirname "$0"); . "$D/../lib/common.sh"; ms_load_config || exit 2
R=$MS_REPO; PHASE=$MS_INTEGRATION_BRANCH; DRY=0; [ "$1" = "--dry" ] && DRY=1
tip=$(ms_gh api "repos/$R/branches/$PHASE" --jq .commit.sha 2>/dev/null) || exit 0
prs=$(ms_gh pr list -R "$R" --state all --limit 60 --json headRefName,headRefOid,state --jq '[.[]|{branch:.headRefName,head:.headRefOid,state:.state}]' 2>/dev/null)
runs=$( for s in queued in_progress; do ms_gh api "repos/$R/actions/runs?status=$s&per_page=40" --jq ".workflow_runs[]|select(.name==\"$MS_CI_WORKFLOW\")|{id:.id,event:.event,branch:.head_branch,sha:.head_sha,created:(.created_at|fromdateiso8601),status:.status}" 2>/dev/null; done | jq -s '.' )
printf '{"now":%s,"tip":"%s","phase":"%s","prs":%s,"runs":%s}' "$(ms_now)" "$tip" "$PHASE" "${prs:-[]}" "${runs:-[]}" | python3 "$D/stale-runs.py" | while read -r id; do
  if [ $DRY = 1 ]; then echo "[dry] would cancel stale run $id"; else ms_gh run cancel "$id" -R "$R" >/dev/null 2>&1 && echo "CANCELLED stale run $id"; fi
done
