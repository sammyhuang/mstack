#!/bin/bash
# usage: safe-merge.sh PR HEAD_SHA VERDICT_FILE   -- the ONLY way to merge a pull request.
# Never merges red, unreviewed, a moved head, a conflicting branch, or onto a red tip. Never reruns anything to get a green.
# Exits 0 when merged, 1 (printing "HOLD: why") otherwise. Set TIP_FIX=1 only for the PR that fixes a red tip.
D=$(dirname "$0"); . "$D/../lib/common.sh"; . "$D/tip-rule.sh"; ms_load_config || exit 2
pr=$1; head=$2; vf=$3; R=$MS_REPO; B=$MS_INTEGRATION_BRANCH
die() { echo "HOLD: $*"; exit 1; }
[ -n "$pr" ] && [ -n "$head" ] && [ -f "$vf" ] || die "usage / verdict file missing"
# the verdict rule lives in ONE tested place: verdict-check.sh
msg=$("$D/verdict-check.sh" "$head" "$vf") || die "$msg"
tip="ok"
while true; do
  st=$(ms_gh pr view "$pr" --repo "$R" --json state,headRefOid,mergeStateStatus --jq '"\(.state) \(.headRefOid) \(.mergeStateStatus)"') || { sleep "$MS_GATE_POLL"; continue; }
  read -r state cur ms <<EOT
$st
EOT
  [ "$state" = MERGED ] && { echo merged; exit 0; }
  [ "$state" = OPEN ] || die "PR is $state"
  [ "$cur" = "$head" ] || die "head moved to ${cur:0:8}; review again"
  [ "$ms" = DIRTY ] && die "merge conflict"
  tsha=$(ms_gh api "repos/$R/branches/$B" --jq .commit.sha 2>/dev/null)
  runs=$(ms_gh run list --repo "$R" --branch "$B" --workflow "$MS_CI_WORKFLOW" --limit 20 --json headSha,status,conclusion --jq ".[]|select(.headSha==\"$tsha\")|\"\(.status) \(.conclusion)\"" 2>/dev/null)
  tip=$(ms_tip_state "$runs"); [ "$TIP_FIX" = 1 ] && tip=ok
  [ "$tip" = red ] && die "the integration branch's run for the current tip ${tsha:0:8} failed: fix the tip first"
  rows=$(ms_gh pr view "$pr" --repo "$R" --json statusCheckRollup --jq '.statusCheckRollup[]|"\(.status) \(.conclusion) \(.name)"')
  bad=$(echo "$rows" | grep -E "^COMPLETED (FAILURE|CANCELLED|TIMED_OUT|ACTION_REQUIRED|STARTUP_FAILURE|STALE)")
  [ -n "$bad" ] && { echo "$bad"; die "red check (no rerun-to-green; fix forward, new head, new review)"; }
  open=$(echo "$rows" | grep -vE "^COMPLETED ")
  if [ -z "$open" ] && [ -n "$rows" ]; then break; fi
  sleep "$MS_GATE_POLL"
done
# the verdicts can change while we waited for CI (a BLOCKING may have landed in another file): check again, right before merging
msg=$("$D/verdict-check.sh" "$head" "$vf") || die "verdict changed before merge: $msg"
ms_gh pr merge "$pr" --repo "$R" --merge --match-head-commit "$head" && ms_gh pr view "$pr" --repo "$R" --json mergeCommit,mergedAt --jq .
