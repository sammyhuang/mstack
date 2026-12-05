#!/bin/bash
# safe-merge: never merges red, unreviewed, a moved head, a conflict, or onto a red tip; merges when everything is green.
. "$(dirname "$0")/lib.sh"
H=cccccccccccccccccccccccccccccccccccccccc; export VC_NO_REMOTE=1
mkdir -p "$T_TMP/reviews/done"; printf 'reviewer-1 review (%s): READY\n' $H > "$T_TMP/reviews/done/r.md"; cp "$T_TMP/reviews/done/r.md" "$T_TMP/v.md"
setup() { rm -f "$FAKE"/*; echo "OPEN $H CLEAN" > "$FAKE/pr_state"; echo tipsha > "$FAKE/tip_sha"; : > "$FAKE/runs"
  printf 'COMPLETED SUCCESS build\nCOMPLETED SUCCESS test\n' > "$FAKE/rows"; }
run() { "$T_ROOT/gate/safe-merge.sh" 7 "${1:-$H}" "$T_TMP/v.md" > "$T_TMP/out.txt" 2>&1; echo $?; }
setup;                                              rc "green merges" 0 "$(run)"; [ -f "$FAKE/merge.log" ] && pass || fail "green: no merge call"
setup; printf 'COMPLETED SUCCESS build\nCOMPLETED FAILURE test\n' > "$FAKE/rows"; rc "red check" 1 "$(run)"; [ ! -f "$FAKE/merge.log" ] && pass || fail "red: merged!"; grep -q "red check" "$T_TMP/out.txt" && pass || fail "red: no reason printed"
setup; printf 'COMPLETED CANCELLED test\n' > "$FAKE/rows";  rc "cancelled check counts as red" 1 "$(run)"; [ ! -f "$FAKE/merge.log" ] && pass || fail "cancelled: merged!"
setup; echo "OPEN dddddddddddddddddddddddddddddddddddddddd CLEAN" > "$FAKE/pr_state"; rc "head moved" 1 "$(run)"; grep -q "head moved" "$T_TMP/out.txt" && pass || fail "moved: no reason"
setup; echo "OPEN $H DIRTY" > "$FAKE/pr_state";          rc "conflict" 1 "$(run)"
setup; echo "CLOSED $H CLEAN" > "$FAKE/pr_state";        rc "closed PR" 1 "$(run)"
setup; echo "MERGED $H CLEAN" > "$FAKE/pr_state";        rc "already merged is fine" 0 "$(run)"; [ ! -f "$FAKE/merge.log" ] && pass || fail "already merged: second merge call"
setup; echo "completed failure" > "$FAKE/runs";          rc "red tip" 1 "$(run)"; [ ! -f "$FAKE/merge.log" ] && pass || fail "red tip: merged!"
setup; echo "completed failure" > "$FAKE/runs"; TIP_FIX=1; export TIP_FIX; rc "the tip-fixing PR may pass a red tip" 0 "$(run)"; unset TIP_FIX
setup; echo "completed cancelled" > "$FAKE/runs";        rc "a cancelled tip run is not red" 0 "$(run)"
setup; rm -f "$T_TMP/reviews/done/r.md"; printf 'reviewer-1 review (%s): BLOCKING\n' $H > "$T_TMP/reviews/done/b.md"; rc "a BLOCKING in another file stops it" 1 "$(run)"; rm -f "$T_TMP/reviews/done/b.md"; cp "$T_TMP/v.md" "$T_TMP/reviews/done/r.md"
setup; rc "a short sha is refused" 1 "$(run abcd1234)"
setup; printf 'IN_PROGRESS \n' > "$FAKE/rows"; "$T_ROOT/gate/safe-merge.sh" 7 $H "$T_TMP/v.md" >/dev/null 2>&1 & p=$!; sleep 2; kill -0 $p 2>/dev/null && { pass; kill $p 2>/dev/null; } || fail "pending checks: the gate must keep waiting"; wait $p 2>/dev/null
[ ! -f "$FAKE/merge.log" ] && pass || fail "pending: merged!"
finish gate
