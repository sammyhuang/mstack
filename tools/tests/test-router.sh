#!/bin/bash
# review routing: short strong queue, security stays with the strong reviewer, idle reviewers take work, one nudge per 10 minutes
. "$(dirname "$0")/lib.sh"
cat >> "$MSTACK_CONFIG" <<CFG
MS_REVIEW_ROOT="$T_TMP/rev"; MS_REVIEWERS="reviewer-1:pA reviewer-2:pB reviewer-3:pC"; MS_STRONG_REVIEWER="reviewer-1"; MS_PASTE_PAUSE=0
CFG
R=$T_TMP/rev; S=$T_TMP/state; export MS_NOW=2000000
printf 'steerer-1|host-a|steerer|s\nreviewer-1|host-a|reviewer|r\nreviewer-2|host-a|reviewer|r\nreviewer-3|host-a|reviewer|r\n' > "$S/roster.txt"
reset() { rm -rf "$R"; mkdir -p "$R/pA" "$R/pB" "$R/pC"; rm -f "$S"/idle.* "$S"/nudged.* "$FAKE/tmux.log"; }
mk() { f="$R/$1/$2.md"; printf '%s\n' "${4:-Security: no}" > "$f"; touch -t "$(date -r $((MS_NOW - $3 * 60)) +%Y%m%d%H%M.%S)" "$f"; }   # dir name age_minutes [security line]
run() { RR_NO_TMUX=${RR_NO_TMUX-1} "$T_ROOT/router/route-reviews.sh" 2>&1; }
reset; mk pA sec1 30 "Security: yes"; mk pA n1 20; mk pA n2 15; mk pA n3 10
out=$(run); eq "strong queue is cut to 2" 2 "$(ls "$R/pA" | wc -l | tr -d ' ')"
[ -f "$R/pA/sec1.md" ] && pass || fail "the security request must stay with the strong reviewer"
eq "the oldest non-security extras moved out" 2 "$(ls "$R/pB" "$R/pC" | grep -c '^n[12].md')"
case "$out" in *"routed n1.md reviewer-1 -> reviewer-2"*) pass;; *) fail "move line missing: $out";; esac
# a request younger than 2 minutes is left alone
reset; mk pA a 1; mk pA b 1; mk pA c 1; run >/dev/null; eq "fresh requests are not moved" 3 "$(ls "$R/pA" | wc -l | tr -d ' ')"
# an idle reviewer with an empty queue takes the oldest of 2
reset; mk pB x 5; mk pB y 4; echo 3 > "$S/idle.reviewer-3"; run >/dev/null; [ -f "$R/pC/x.md" ] && pass || fail "idle reviewer did not take the oldest"
# not idle: nothing is taken
reset; mk pB x 5; mk pB y 4; echo 0 > "$S/idle.reviewer-3"; run >/dev/null; eq "a busy reviewer takes nothing" 0 "$(ls "$R/pC" | wc -l | tr -d ' ')"
# one waiting request of less than 8 minutes is not stolen; at 8+ it is
reset; mk pB x 5; echo 3 > "$S/idle.reviewer-3"; run >/dev/null; eq "a single young request stays" 0 "$(ls "$R/pC" | wc -l | tr -d ' ')"
reset; mk pB x 9; echo 3 > "$S/idle.reviewer-3"; run >/dev/null; eq "a single old request is taken" 1 "$(ls "$R/pC" | wc -l | tr -d ' ')"
# a security request is never given to a non-strong reviewer
reset; mk pA s1 30 "Security: yes"; mk pA s2 25 "Security: yes"; echo 3 > "$S/idle.reviewer-2"; echo 3 > "$S/idle.reviewer-3"; run >/dev/null; eq "security requests stay" 2 "$(ls "$R/pA" | wc -l | tr -d ' ')"
# nudge: once, then not again within 10 minutes
reset; mk pB w 6; echo 3 > "$S/idle.reviewer-2"; RR_NO_TMUX= run >/dev/null; grep -q "send-keys -t reviewer-2 Enter" "$FAKE/tmux.log" && pass || fail "no nudge sent"
: > "$FAKE/tmux.log"; RR_NO_TMUX= run >/dev/null; [ ! -s "$FAKE/tmux.log" ] && pass || fail "nudged twice within 10 minutes"
export MS_NOW=$((MS_NOW+700)); touch -t "$(date -r $((MS_NOW - 600)) +%Y%m%d%H%M.%S)" "$R/pB/w.md"; RR_NO_TMUX= run >/dev/null; grep -q "send-keys -t reviewer-2 Enter" "$FAKE/tmux.log" && pass || fail "no second nudge after 10 minutes"
finish router
