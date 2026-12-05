#!/bin/bash
# usage: hosted-spend.sh [SINCE_ISO]   estimate the spend on GitHub-hosted runners since a date (per-job minutes rounded up, rates from the config).
# SLOW (one API call per run): never call it inside a loop; use hosted-spend-cached.sh.
D=$(dirname "$0"); . "$D/../lib/common.sh"; ms_load_config || exit 2
since=${1:-$MS_SPEND_SINCE}
for r in $(ms_gh run list -R "$MS_REPO" --limit 400 --json databaseId,createdAt --jq ".[]|select(.createdAt>\"$since\")|.databaseId"); do
  ms_gh api "repos/$MS_REPO/actions/runs/$r/jobs?per_page=100" --jq '.jobs[]|select(.runner_name!=null and (.runner_name|test("^GitHub Actions")))|select(.completed_at!=null)|"\(.labels|join(",")) \(((.completed_at|fromdate)-(.started_at|fromdate))/60|ceil)"' 2>/dev/null
done | awk -v rw="$MS_RATE_WINDOWS" -v rl="$MS_RATE_LINUX" -v rm="$MS_RATE_MACOS" -v since="$since" '{ if ($1 ~ /windows/) w+=$2; else if ($1 ~ /mac/) m+=$2; else l+=$2 } END { printf "hosted minutes since %s: windows %d, linux %d, macos %d  est $%.2f\n", since, w,l,m, w*rw+l*rl+m*rm }'
