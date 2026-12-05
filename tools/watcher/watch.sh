#!/bin/bash
# The watcher: the steerer's eyes. Prints one block of events at a time; the steerer reads it, acts, and answers in a line or two.
# usage: STREAM=1 watch.sh      stream events forever (run it under a monitor that expires; restart at the expiry notice; never with a bare &)
#        watch.sh               print the first new event block and exit
#        watch.sh --selftest    print every check once and exit
#        watch.sh stop          stop the running watcher (pid file, exact)
# Gates and the feeder run detached and survive a watcher restart. A slow step must never run inline: the heartbeat file proves the loop is alive.
D=$(dirname "${BASH_SOURCE[0]}"); . "$D/../lib/common.sh"; . "$D/../lib/classify.sh"; . "$D/../lib/panes.sh"; . "$D/../lib/deliver.sh"; ms_load_config || exit 2
SEEN="$MS_STATE_DIR/watch.seen"; HB="$MS_STATE_DIR/heartbeat"; LOG="$MS_STATE_DIR/watch.log"; touch "$SEEN"
ev=""; fleet=""
emit() { # key text [cooldown seconds]: dedupe by key
  local k="$1" t="$2" cd="${3:-0}" last; last=$(grep -F "$k|" "$SEEN" | tail -1 | cut -d'|' -f2)
  if [ -z "$last" ] || { [ "$cd" -gt 0 ] && [ $(( $(ms_now) - last )) -gt "$cd" ]; }; then echo "$k|$(ms_now)" >> "$SEEN"; ev="$ev
 - $t"; fi; }
verdicts() { # "sha STATUS" for every verdict line in the done files (local and remote)
  { for d in $MS_REVIEW_DONE_DIRS; do cat "$d"/*.md 2>/dev/null; done
    for r in $MS_REVIEW_REMOTE_DONE; do ms_ssh "${r%%:*}" "cat ${r#*:}/*.md" 2>/dev/null; done; } | grep -E "^$MS_REVIEWER_RE review \([0-9a-f]{40}\): (READY|BLOCKING)" | grep -v 'READY|BLOCKING' | sed -E 's/.*\(([0-9a-f]{40})\): (READY|BLOCKING).*/\1 \2/'
}
queue_ages() { # "reviewer file age_min" for every waiting review request
  for e in $MS_REVIEWERS; do for f in "$MS_REVIEW_ROOT/${e#*:}"/*.md; do [ -f "$f" ] && echo "${e%%:*} $(basename "$f") $(( ( $(ms_now) - $(ms_mtime "$f") ) / 60 ))"; done; done
}
# check_session NAME KIND PANE: the per-session events. PANE is the last lines of its screen ("" = unreadable). Sets $fleet.
check_session() { local s=$1 kind=$2 p=$3 sig sf stuck tm tk state asks ctx c rq q ia
  [ -z "$p" ] && { emit "nopane-$s" "NO PANE for $s (session gone?)" 3600; return; }
  sig=$(echo "$p" | tail -30 | sed -E 's/[0-9]+h [0-9]+m [0-9]+s|[0-9]+m [0-9]+s|[0-9]+s/T/g' | cksum | cut -d' ' -f1); sf="$MS_STATE_DIR/sig.$s"   # the screen with all timers removed
  [ "$(cut -d' ' -f1 "$sf" 2>/dev/null)" = "$sig" ] || echo "$sig $(ms_now)" > "$sf"; stuck=$(( ( $(ms_now) - $(cut -d' ' -f2 "$sf") ) / 60 ))
  tm=$(turn_min "$p"); tk=$(turn_tok "$p")
  if busy "$p"; then
    [ -n "$tm" ] && [ "${tm:-0}" -ge 90 ] && emit "longturn-$s-$((tm/60))" "LONG TURN: $s has run ${tm} min in ONE turn (tokens ${tk:-?}): read the pane; interrupt, ask for status, hand it its next item" 3600
    [ "$stuck" -ge 25 ] && emit "noprogress-$s" "NO PROGRESS: $s looks busy but its screen has not changed in ${stuck} min (timers ignored): hung? read the pane" 2400
    state="run${tm:+(${tm}m)}"
  else state="IDLE"; fi
  fleet="$fleet $s=$state"
  ctx=$(echo "$p" | grep -oE 'context: [0-9]+%' | tail -1 | grep -oE '[0-9]+'); [ -n "$ctx" ] && [ "$ctx" -ge 85 ] && emit "ctx-$s-$((ctx/5))" "CONTEXT HIGH: $s is at ${ctx}% of its context: tell it to compact between jobs, or restart it fresh" 3600
  asks=$(echo "$p" | tail -25 | grep -vE "^[❯ ]*$MS_STEERER|$MS_STEERER (ORDER|NOTE|RULE|NEXT|PRIORITY)" | grep -iE "waiting (on|for) ($MS_STEERER|your)|$MS_STEERER'?s (go-ahead|confirmation|decision|call|ok|answer)|asks? $MS_STEERER|(need|needs|awaiting) (a |your )?(decision|answer|go-ahead|confirmation)|until $MS_STEERER" | tail -1)
  [ -n "$asks" ] && emit "ask-$s-$(echo "$asks" | cksum | cut -d' ' -f1)" "ASKS ME: $s: ${asks:0:170}" 1800
  if ! busy "$p"; then
    ia=$(( ( $(ms_now) - $(cat "$MS_STATE_DIR/idlesince.$s" 2>/dev/null || ms_now) ) / 60 ))
    q=0; [ -s "$MS_QUEUE_DIR/$s.q" ] && q=1
    for e in $MS_REVIEWERS; do [ "${e%%:*}" = "$s" ] && [ -n "$(ls "$MS_REVIEW_ROOT/${e#*:}"/*.md 2>/dev/null)" ] && q=1; done
    # the feeder normally sends work within a few minutes: only a LONG idle with work waiting is worth saying
    [ "$q" = 1 ] && [ "$ia" -ge "$MS_IDLE_ALERT_MIN" ] && emit "idle-$s" "IDLE: $s has been idle ${ia} min with work waiting (feeder lag? read the pane)" 1500
    echo "$p" | grep -vE '^(❯|│ >|>)' | grep -qE 'Do you want to proceed|Approve once|\(y/n\)|Need your OK' && emit "approve-$s" "$s sits at an APPROVAL PROMPT: steer it" 600
    # a grayed next-prompt suggestion looks like unsent text; only a real, long line with nothing running is worth a look
    echo "$p" | grep -qE '^❯ .{12,}' && ! echo "$p" | grep -qE 'esc to interrupt' && emit "unsent-$s" "$s has text in its input box (it may be only a grayed suggestion: read the pane before pressing Enter)" 900
  fi
}
check_all() { local prs V PQ GATES tip n sha ms ready blk chk ar ia l off sp
  [ -d "$MS_REPO_DIR/.git" ] && git -C "$MS_REPO_DIR" fetch -q origin 2>/dev/null
  # 1 the tip: failed runs of the CURRENT tip sha only
  tip=$(git -C "$MS_REPO_DIR" rev-parse "origin/$MS_INTEGRATION_BRANCH" 2>/dev/null)
  for wf in $( [ -n "$tip" ] && ms_gh run list -R "$MS_REPO" --branch "$MS_INTEGRATION_BRANCH" --limit 12 --json headSha,workflowName,status,conclusion --jq ".[]|select(.headSha==\"$tip\")|select(.status==\"completed\" and .conclusion==\"failure\")|.workflowName|gsub(\" \";\"_\")" 2>/dev/null ); do emit "tipfail-${tip:0:8}-$wf" "TIP RED: $wf failed at ${tip:0:8} (fix forward, no rerun-to-green)"; done
  # 2 pull requests
  prs=$(ms_gh pr list -R "$MS_REPO" --state open --json number,headRefOid,mergeStateStatus,baseRefName --jq ".[]|select(.baseRefName==\"$MS_INTEGRATION_BRANCH\")|\"\(.number) \(.headRefOid) \(.mergeStateStatus)\"" 2>/dev/null)
  V=$(verdicts); PQ=$(queue_ages); GATES=$("$D/../gate/gates.sh")
  while read -r n sha ms; do [ -z "$n" ] && continue
    emit "newpr-$n" "NEW PR #$n head ${sha:0:8}"
    ready=$(echo "$V" | grep -c "^$sha READY"); blk=$(echo "$V" | grep -c "^$sha BLOCKING")
    chk=$(ms_gh pr checks "$n" -R "$MS_REPO" --json name,bucket --jq '.[]|select(.bucket=="fail")|.name' 2>/dev/null)
    if [ -n "$chk" ]; then ar=$("$D/../ci/flake-rerun.sh" "$n" 2>>"$LOG"); case "$ar" in AUTO-RERUN*) emit "autorerun-$n-${sha:0:8}" "$ar"; chk="";; esac; fi
    [ -n "$chk" ] && while read -r c; do emit "fail-$n-${sha:0:8}-$c" "PR #$n CHECK FAILED: $c (read the log; a parked leg is not a failure; no rerun-to-green unless documented infrastructure)"; done <<EOT
$chk
EOT
    [ "$blk" -gt 0 ] && emit "blk-$n-${sha:0:8}" "PR #$n BLOCKING verdict at current head ${sha:0:8}: the owner of the PR must fix"
    [ "$ready" -gt 0 ] && [ "$blk" -gt 0 ] && emit "conflict-$n-${sha:0:8}" "PR #$n has BOTH READY and BLOCKING at ${sha:0:8}: BLOCKING wins, do not gate"
    if [ "$ready" -gt 0 ] && [ "$blk" -eq 0 ] && [ -z "$chk" ]; then echo "$GATES" | grep -q "^$n $sha" || emit "ungated-$n-${sha:0:8}" "PR #$n READY at ${sha:0:8} but NO merge gate armed (read the findings first)" 600; fi
    [ "$ms" = DIRTY ] && emit "dirty-$n-${sha:0:8}" "PR #$n has a MERGE CONFLICT (DIRTY)"
  done <<EOT
$prs
EOT
  # 2b READY branches with no open PR
  "$D/ready-branches.sh" <(echo "$V") <(echo "$prs") 2>>"$LOG" | while read -r rbn rbs; do emit "readybranch-$rbn-${rbs:0:8}" "BRANCH $rbn is READY at ${rbs:0:8} but has NO open PR: open it (or say it is not needed)" 1800; done
  # 3 review requests waiting too long
  while read -r who f age; do [ -n "$f" ] && [ "$age" -gt 10 ] && emit "pend-$who-$f" "REVIEW WAITING ${age}m for $who: $f" 900; done <<EOT
$PQ
EOT
  # 4 sessions, from one pane dump per host
  for host in $(ms_roster | awk '{print $2}' | sort -u); do
    names=$(ms_roster | awk -v h="$host" '$2==h && $3!="steerer"{print $1}'); dump=$(ms_panes_host "$host" $names)
    for s in $names; do kind=$(ms_roster | awk -v s="$s" '$1==s{print $3}'); check_session "$s" "$kind" "$(ms_pane_of "$dump" "$s")"; done
  done
  [ -n "$fleet" ] && emit "fleet-$(( $(ms_now) / 1800 ))" "FLEET STATE:$fleet"
  # 5 infrastructure: load, offline runners, spend
  l=$(uptime | sed 's/.*averages: //' | awk '{print int($2)}'); [ "${l:-0}" -gt "$MS_LOAD_WARN" ] && emit "load-local" "local 5-min load $l (>$MS_LOAD_WARN). Top: $(ps -Ao pcpu,args -r | head -4 | tail -3 | awk '{printf "%s%% %s | ", $1, substr($0, index($0,$2), 38)}')" 1200
  for host in $(ms_roster | awk '{print $2}' | sort -u); do ms_is_local "$host" && continue; l=$(ms_ssh "$host" uptime 2>/dev/null | sed 's/.*averages: //' | awk '{print int($2)}'); [ "${l:-0}" -gt "$MS_LOAD_WARN" ] && emit "load-$host" "$host load ${l} (>$MS_LOAD_WARN): memory starved?" 1200; done
  if [ -n "$MS_RUNNER_OFFLINE_RE" ]; then off=$(ms_gh api "repos/$MS_REPO/actions/runners" --jq "[.runners[]|select(.status==\"offline\" and (.name|test(\"$MS_RUNNER_OFFLINE_RE\")))]|length" 2>/dev/null); [ "${off:-0}" -gt 0 ] && emit "runner-off" "$off watched runner(s) OFFLINE" 1800; fi
  sp=$("$D/../ci/spend-guard.sh" 2>/dev/null); case "$sp" in STOP*|ALERT*) emit "spend-${sp%%:*}" "$sp" 3600;; esac
  # 6 helpers: review routing, stale runs, the scarce-lane governor
  "$D/../router/route-reviews.sh" 2>>"$LOG" | grep -E '^ - routed' | while read -r l; do emit "route-$(ms_now)-$RANDOM" "${l# - }"; done
  "$D/../ci/reap-stale-runs.sh" 2>>"$LOG" | grep '^CANCELLED' | while read -r l; do emit "reap-$(ms_now)-$RANDOM" "$l (stale: old tip, closed PR or moved head): frees a runner"; done
  ms_every lane 120 && "$D/../ci/lane-governor.sh" >> "$MS_STATE_DIR/lane-governor.log" 2>&1
  # 7 the feeder: sessions idle with a queue and nothing dispatched for a long time
  local stalled=""; for sq in "$MS_QUEUE_DIR"/*.q; do [ -s "$sq" ] || continue; local sn; sn=$(basename "$sq" .q); [ $(( $(ms_now) - $(ms_mtime "$sq") )) -ge $(( 12 * 60 )) ] || continue
    [ -f "$MS_STATE_DIR/idlesince.$sn" ] || continue; ia=$(( ( $(ms_now) - $(cat "$MS_STATE_DIR/idlesince.$sn") ) / 60 )); local da=$(( ( $(ms_now) - $(cat "$MS_QUEUE_DIR/$sn.last" 2>/dev/null || echo 0) ) / 60 ))
    [ "$ia" -ge 12 ] && [ "$da" -ge 12 ] && stalled="$stalled $sn"; done
  [ -n "$stalled" ] && emit "feeder-stalled-$(( $(ms_now) / 900 ))" "FEEDER STALLED?:$stalled have queued items but nothing was dispatched: check the order mutex (it expires after 90 s), the feeder pid, and dispatch.log"
}
selftest() { echo "tip $(git -C "$MS_REPO_DIR" rev-parse "origin/$MS_INTEGRATION_BRANCH" 2>/dev/null | cut -c1-8)"; echo "PRs:"; ms_gh pr list -R "$MS_REPO" --state open --json number,headRefOid --jq '.[]|"\(.number) \(.headRefOid[0:8])"'
  echo "verdicts(count) $(verdicts | sort -u | wc -l | tr -d ' ')"; echo "waiting reviews:"; queue_ages; echo "gates:"; "$D/../gate/gates.sh"
  for host in $(ms_roster | awk '{print $2}' | sort -u); do names=$(ms_roster | awk -v h="$host" '$2==h && $3!="steerer"{print $1}'); dump=$(ms_panes_host "$host" $names)
    for s in $names; do p=$(ms_pane_of "$dump" "$s"); if [ -z "$p" ]; then echo "$s NOPANE"; elif busy "$p"; then echo "$s busy"; else echo "$s IDLE"; fi; done; done; }
main() {
  if [ "$1" = stop ]; then p=$(cat "$MS_STATE_DIR/lock.watcher/pid" 2>/dev/null); [ -n "$p" ] && ps -p "$p" -o args= | grep -q "watch.sh" && kill "$p" && echo "watcher stopped" || echo "watcher not running"; rm -rf "${MS_STATE_DIR:?}/lock.watcher"; return 0; fi
  [ "$1" = "--selftest" ] && { selftest; return 0; }
  ms_lock watcher || { echo "watcher already running (pid $(cat "$MS_STATE_DIR/lock.watcher/pid"))"; return 0; }; trap 'ms_unlock watcher' EXIT
  if [ "$STREAM" = 1 ] && ! [ -d "$MS_STATE_DIR/lock.feeder" ]; then ms_detach "$MS_STATE_DIR/feeder.out" "$D/../feeder/loop.sh"; fi   # the feeder is its own process: a watcher restart cannot orphan its lock
  local lasthb; lasthb=$(ms_now)
  while true; do
    touch "$HB"; ev=""; fleet=""; check_all 2>>"$LOG"
    if [ -n "$ev" ]; then echo "WATCH-EVENTS $(date -u +%H:%MZ):$ev"; [ "$STREAM" = 1 ] || return 0; lasthb=$(ms_now); fi
    # in stream mode nothing is printed for "nothing new" (no wake-up is spent); the heartbeat FILE is what the backstop reads
    if [ $(( $(ms_now) - lasthb )) -ge 600 ]; then [ "$STREAM" = 1 ] && lasthb=$(ms_now) || { echo "WATCH-HEARTBEAT $(date -u +%H:%MZ): nothing new in 10 min (watcher healthy)"; return 0; }; fi
    sleep "$MS_WATCH_SECS"
  done
}
[ "${BASH_SOURCE[0]}" = "$0" ] && main "$@"
