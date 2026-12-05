#!/bin/bash
# arming gates: one pid file per PR, exact process checks (a foreign process is never killed), a restart replaces only its own gate
. "$(dirname "$0")/lib.sh"; S=$T_TMP/state
H=eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee; export VC_NO_REMOTE=1
printf 'reviewer-1 review (%s): READY\n' $H > "$T_TMP/v.md"; mkdir -p "$T_TMP/reviews/done"; cp "$T_TMP/v.md" "$T_TMP/reviews/done/r.md"
echo "OPEN $H CLEAN" > "$FAKE/pr_state"; echo tipsha > "$FAKE/tip_sha"; : > "$FAKE/runs"; printf 'IN_PROGRESS \n' > "$FAKE/rows"   # checks pending: the gate waits
cleanup() { for f in "$S"/gates/*.pid; do [ -f "$f" ] && kill "$(cut -d' ' -f1 "$f")" 2>/dev/null; done; [ -n "$FOREIGN" ] && kill "$FOREIGN" 2>/dev/null; }; trap 'cleanup; rm -rf "$T_TMP"' EXIT
"$T_ROOT/gate/arm-gate.sh" 7 $H "$T_TMP/v.md" >/dev/null; sleep 1
eq "an armed gate is listed" "7 $H" "$("$T_ROOT/gate/gates.sh")"
old=$(cut -d' ' -f1 "$S/gates/7.pid"); "$T_ROOT/gate/arm-gate.sh" 7 $H "$T_TMP/v.md" >/dev/null; sleep 1
kill -0 "$old" 2>/dev/null && fail "the old gate of the same PR must be stopped" || pass
eq "still exactly one gate for the PR" 1 "$("$T_ROOT/gate/gates.sh" | wc -l | tr -d ' ')"
[ -f "$S/gates/7.args" ] && pass || fail "the arguments are recorded so a rerun can re-arm the same gate"
# a pid file that points at somebody else's process: not listed, never killed
sleep 60 & FOREIGN=$!; echo "$FOREIGN $H" > "$S/gates/8.pid"
eq "a foreign process is not listed as a gate" "7 $H" "$("$T_ROOT/gate/gates.sh")"
"$T_ROOT/gate/arm-gate.sh" 8 $H "$T_TMP/v.md" >/dev/null; kill -0 "$FOREIGN" 2>/dev/null && pass || fail "arm-gate killed a process that is not a gate"
# bad input is refused
"$T_ROOT/gate/arm-gate.sh" "7; rm -rf x" $H "$T_TMP/v.md" >/dev/null 2>&1; rc "a non-numeric PR is refused" 1 $?
"$T_ROOT/gate/arm-gate.sh" 7 abcd "$T_TMP/v.md" >/dev/null 2>&1; rc "a short sha is refused" 1 $?
finish arm
