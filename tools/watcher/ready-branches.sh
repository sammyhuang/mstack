#!/bin/bash
# usage: ready-branches.sh VERDICTS_FILE PRS_FILE
# Prints "<branch> <sha>" for remote branches whose tip has a READY verdict (and no BLOCKING), is not merged into the integration branch, has no open PR,
# is not in the ignore list, and is not merely a PART of a batch/* branch (a batch/* branch itself counts).
# VERDICTS_FILE lines: "<sha> READY|BLOCKING". PRS_FILE lines: "<number> <head sha> <state>".
D=$(dirname "$0"); . "$D/../lib/common.sh"; ms_load_config || exit 2
repo=$MS_REPO_DIR; phase=$MS_INTEGRATION_BRANCH; V=$1; PRS=$2; IG=${MS_IGNORE_BRANCHES:-/dev/null}; [ -f "$IG" ] || IG=/dev/null
for rb in $(git -C "$repo" for-each-ref --sort=-committerdate --format='%(refname:short)' refs/remotes/origin 2>/dev/null | head -120 | grep -vE "origin/(HEAD|develop|main)$" | grep -vxF "origin/$phase"); do
  bsha=$(git -C "$repo" rev-parse "$rb" 2>/dev/null) || continue
  git -C "$repo" merge-base --is-ancestor "$bsha" "origin/$phase" 2>/dev/null && continue
  grep -qxF "${rb#origin/}" "$IG" 2>/dev/null && continue
  part=0; for ob in $(git -C "$repo" for-each-ref --format='%(refname:short)' 'refs/remotes/origin/batch/*' 2>/dev/null); do [ "$ob" = "$rb" ] && continue; git -C "$repo" merge-base --is-ancestor "$bsha" "$ob" 2>/dev/null && part=1; done
  [ $part = 1 ] && continue
  grep -q "^$bsha READY" "$V" || continue
  grep -q "^$bsha BLOCKING" "$V" && continue
  grep -q " $bsha " "$PRS" && continue
  echo "${rb#origin/} $bsha"
done
