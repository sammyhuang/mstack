#!/bin/bash
# the feeder's timing rules, with a fake clock
. "$(dirname "$0")/lib.sh"
S=$T_TMP/state; Q=$S/queues; export MS_NOW=100000
cat > "$S/roster.txt" <<R
# comment
steerer-1|host-a|steerer|the steerer
builder-a|host-a|builder|local builder
builder-b|host-b|builder|remote builder
reviewer-1|host-a|reviewer|reviewer
bad name|host-a|builder|a name with a space is never used
R
reset() { rm -f "$S"/idlesince.* "$S"/bg.* "$Q"/* "$FAKE"/tmux.log "$T_TMP/ssh.log"; }
run() { "$T_ROOT/feeder/dispatch.sh" "$@" 2>&1; }
echo "do the first thing" > "$Q/builder-a.q"; echo "do the second thing" >> "$Q/builder-a.q"
reset; echo "do the first thing" > "$Q/builder-a.q"; echo "do the second thing" >> "$Q/builder-a.q"
echo $((MS_NOW-120)) > "$S/idlesince.builder-a";  eq "idle 2 minutes: nothing yet" "" "$(run | grep -c DISPATCHED | sed 's/^0$//')"
echo $((MS_NOW-180)) > "$S/idlesince.builder-a";  out=$(run); case "$out" in *"DISPATCHED to builder-a: do the first thing"*) pass;; *) fail "idle 3 minutes should dispatch: $out";; esac
eq "the sent line is removed from the queue" "do the second thing" "$(cat "$Q/builder-a.q")"
eq "the item is logged as done" 1 "$(grep -c 'do the first thing' "$Q/builder-a.done")"
eq "last dispatch time is recorded" "$MS_NOW" "$(cat "$Q/builder-a.last")"
grep -q "send-keys -t builder-a Enter" "$FAKE/tmux.log" && pass || fail "the local session was not sent Enter"
[ ! -f "$S/idlesince.builder-a" ] && pass || fail "the idle clock must restart after a dispatch"
grep -q "steerer-1 NEXT ITEM" "$S/dispatch.msg.builder-a" && grep -q "1 more queued" "$S/dispatch.msg.builder-a" && pass || fail "wrapper text wrong: $(cat "$S/dispatch.msg.builder-a")"
# the gap between two items to the same session
echo $((MS_NOW-600)) > "$S/idlesince.builder-a"; echo $((MS_NOW-100)) > "$Q/builder-a.last"; out=$(run); case "$out" in *DISPATCHED*) fail "sent again after only 100 s";; *) pass;; esac
echo $((MS_NOW-300)) > "$Q/builder-a.last"; out=$(run); case "$out" in *"second thing"*) pass;; *) fail "should send after 300 s: $out";; esac
# background tasks need one more minute
reset; echo "item" > "$Q/builder-a.q"; echo $((MS_NOW-190)) > "$S/idlesince.builder-a"; echo 1 > "$S/bg.builder-a"; out=$(run); case "$out" in *DISPATCHED*) fail "3 min with background tasks must wait";; *) pass;; esac
echo $((MS_NOW-250)) > "$S/idlesince.builder-a"; out=$(run); case "$out" in *DISPATCHED*) pass;; *) fail "4 min with background tasks should send";; esac
# an empty queue is reported, not dispatched
reset; : > "$Q/builder-a.q"; echo $((MS_NOW-600)) > "$S/idlesince.builder-a"; out=$(run); case "$out" in *"QUEUE EMPTY: builder-a"*) pass;; *) fail "empty queue not reported: $out";; esac
# dry run changes nothing
reset; echo "item" > "$Q/builder-a.q"; echo $((MS_NOW-600)) > "$S/idlesince.builder-a"; out=$(run --dry); case "$out" in *"[dry] would dispatch to builder-a"*) pass;; *) fail "dry run";; esac
eq "dry run leaves the queue" "item" "$(cat "$Q/builder-a.q")"
# a remote session goes through ms_ssh
reset; echo "remote item" > "$Q/builder-b.q"; echo $((MS_NOW-600)) > "$S/idlesince.builder-b"; run >/dev/null; grep -q "FAKE-SSH host-b" "$T_TMP/ssh.log" && pass || fail "remote delivery did not use ms_ssh"
# the steerer, reviewers and unsafe names never get queue items
reset; for n in steerer-1 reviewer-1; do echo "x" > "$Q/$n.q"; echo $((MS_NOW-600)) > "$S/idlesince.$n"; done; out=$(run); case "$out" in *DISPATCHED*|*"QUEUE EMPTY: steerer"*|*"QUEUE EMPTY: reviewer"*) fail "steerer or reviewer was fed: $out";; *) pass;; esac
case "$(run)" in *"bad name"*|*"QUEUE EMPTY: bad"*) fail "an unsafe session name was used";; *) pass;; esac
# the clocks from a pane: busy resets, idle starts the clock, bg flag
. "$T_ROOT/lib/common.sh"; ms_load_config; . "$T_ROOT/lib/classify.sh"; . "$T_ROOT/lib/panes.sh"
reset; ms_update_clocks builder-a "$(printf '❯ \n  ⏵⏵ bypass permissions on · 2 shells')"; [ -f "$S/idlesince.builder-a" ] && pass || fail "idle pane must start the clock"; eq "bg flag" 1 "$(cat "$S/bg.builder-a")"
ms_update_clocks builder-a "$(printf '✻ Working… (3s · ↓ 1k tokens)\n  esc to interrupt')"; [ ! -f "$S/idlesince.builder-a" ] && pass || fail "busy pane must clear the clock"
# a stale mutex is removed instead of freezing delivery forever
mkdir -p "$S/mutex.order"; touch -t 202001010000 "$S/mutex.order"; ms_mutex_take order 5 && pass || fail "stale mutex was not removed"; ms_mutex_drop order
finish feeder
