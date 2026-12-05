#!/bin/bash
# the spend guard and the never-blocking cache
. "$(dirname "$0")/lib.sh"; S=$T_TMP/state; C=$S/hosted-spend.cache
g() { "$T_ROOT/ci/spend-guard.sh" 2>&1; }
printf 'hosted minutes since x: windows 1, linux 2, macos 0  est $12.50\n' > "$C"; out=$(g); rc "under the alert line" 0 $?; case "$out" in ok*) pass;; *) fail "ok line: $out";; esac
printf 'hosted minutes since x: windows 1, linux 2, macos 0  est $85.00\n' > "$C"; out=$(g); rc "alert is not a stop" 0 $?; case "$out" in ALERT*) pass;; *) fail "alert line: $out";; esac
printf 'hosted minutes since x: windows 1, linux 2, macos 0  est $121.00\n' > "$C"; out=$(g); rc "over the stop line" 2 $?; case "$out" in STOP*) pass;; *) fail "stop line: $out";; esac
# the cached wrapper returns the old cache at once, even when it is stale and the refresh is slow
printf 'hosted minutes since x: windows 1, linux 2, macos 0  est $33.00\n' > "$C"; touch -t 202001010000 "$C"
t0=$(date +%s); out=$("$T_ROOT/ci/hosted-spend-cached.sh"); t1=$(date +%s)
case "$out" in *'$33.00'*) pass;; *) fail "stale cache not returned at once: $out";; esac; [ $((t1-t0)) -le 2 ] && pass || fail "the cached wrapper blocked for $((t1-t0)) s"
rm -f "$C"; out=$("$T_ROOT/ci/hosted-spend-cached.sh"); case "$out" in *"no cache yet"*) pass;; *) fail "no-cache message: $out";; esac
sleep 2; rm -rf "$S/spend-refreshing"
finish spend
