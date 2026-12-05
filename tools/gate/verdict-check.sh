#!/bin/bash
# usage: verdict-check.sh FULL_HEAD_SHA [VERDICT_FILE]
# Exit 0 only if, across ALL done files (every directory in MS_REVIEW_DONE_DIRS, every remote one, and the given file), there is at least one real
# "<reviewer> review (<head>): READY" line for this exact 40-character head, NO "... BLOCKING" line for it, and the request template ("READY|BLOCKING") never counts.
# The given file is only an extra source: a stale copy can never hide a later BLOCKING in another file.
. "$(dirname "$0")/../lib/common.sh"; ms_load_config || exit 2
head=$1; vf=$2
[ ${#head} -eq 40 ] || { echo "head must be the full 40-char sha"; exit 1; }
DIRS=${VC_DIRS:-$MS_REVIEW_DONE_DIRS}
lines=$( {
  for d in $DIRS; do cat "$d"/*.md 2>/dev/null; done
  [ -n "$vf" ] && cat "$vf" 2>/dev/null
  if [ -z "$VC_NO_REMOTE" ]; then for r in $MS_REVIEW_REMOTE_DONE; do ms_ssh "${r%%:*}" "cat ${r#*:}/*.md" 2>/dev/null; done; fi
} | grep -E "^$MS_REVIEWER_RE review \($head\): " | grep -v "READY|BLOCKING" )
[ -n "$lines" ] || { echo "no verdict line for the exact head ${head:0:8}"; exit 1; }
echo "$lines" | grep -qE "\): BLOCKING" && { echo "a BLOCKING verdict exists for this head (in some done file)"; exit 1; }
echo "$lines" | grep -qE "\): READY([^A-Za-z|]|$)" || { echo "no READY verdict at this head: $(echo "$lines" | head -1)"; exit 1; }
exit 0
