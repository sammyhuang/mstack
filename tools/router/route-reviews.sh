#!/bin/bash
# Balance review requests across the reviewers' queue directories (MS_REVIEWERS="name:dir ..."). Idempotent; prints one line per move.
# 1) the strong reviewer's queue is kept short: when it holds more than 2, the OLDEST non-security extras move to the least loaded other queue.
# 2) an idle reviewer with an empty queue takes the oldest item from a queue holding 2+ (or 1 that has waited 8+ minutes); a request marked
#    "Security: yes" is never moved to anyone but the strong reviewer.
# 3) a request that has waited 4+ minutes while its reviewer is idle gets one nudge (at most one per 10 minutes per reviewer).
# RR_NO_TMUX=1 skips the nudges (used by tests). Idle reads come from $MS_STATE_DIR/idle.<reviewer>, written by the feeder loop.
D=$(dirname "$0"); . "$D/../lib/common.sh"; . "$D/../lib/classify.sh"; . "$D/../lib/panes.sh"; . "$D/../lib/deliver.sh"; ms_load_config || exit 2
Q=$MS_REVIEW_ROOT; msg=""; strong=$MS_STRONG_REVIEWER
names=""; dirs=""; for e in $MS_REVIEWERS; do names="$names ${e%%:*}"; done
dir_of() { for e in $MS_REVIEWERS; do [ "${e%%:*}" = "$1" ] && { echo "$Q/${e#*:}"; return; }; done; }
cnt() { ls "$1"/*.md 2>/dev/null | wc -l | tr -d ' '; }
age_min() { echo $(( ( $(ms_now) - $(ms_mtime "$1") ) / 60 )); }
is_sec() { grep -qiE '^Security: *yes' "$1"; }
idle_reads() { cat "$MS_STATE_DIR/idle.$1" 2>/dev/null || echo 0; }
least_loaded_other() { local best="" bc=999 n c; for n in $names; do [ "$n" = "$strong" ] && continue; c=$(cnt "$(dir_of "$n")"); [ "$c" -lt "$bc" ] && { bc=$c; best=$n; }; done; echo "$best"; }
for n in $names; do mkdir -p "$(dir_of "$n")"; done
# 1) keep the strong reviewer's queue short
sd=$(dir_of "$strong")
if [ -n "$sd" ] && [ "$(cnt "$sd")" -gt 2 ]; then
  while IFS= read -r f; do
    [ "$(cnt "$sd")" -le 2 ] && break; is_sec "$f" && continue; [ "$(age_min "$f")" -lt 2 ] && continue
    to=$(least_loaded_other); [ -n "$to" ] || break
    mv "$f" "$(dir_of "$to")/" && msg="$msg
 - routed $(basename "$f") $strong -> $to"
  done < <(ls -tr "$sd"/*.md 2>/dev/null)
fi
# 2) work stealing by idle, empty reviewers
for taker in $names; do td=$(dir_of "$taker"); [ "$(cnt "$td")" -eq 0 ] && [ "$(idle_reads "$taker")" -ge 2 ] || continue
  for giver in $names; do [ "$giver" = "$taker" ] && continue; gd=$(dir_of "$giver"); gc=$(cnt "$gd"); [ "$gc" -ge 1 ] || continue
    while IFS= read -r f; do
      if is_sec "$f" && [ "$taker" != "$strong" ]; then continue; fi
      oage=$(age_min "$f"); if [ "$gc" -ge 2 ] || [ "$oage" -ge 8 ]; then mv "$f" "$td/" && msg="$msg
 - routed $(basename "$f") $giver -> $taker (idle reviewer takes work)"; break 2; fi
      break
    done < <(ls -tr "$gd"/*.md 2>/dev/null)
  done
done
# 3) nudge an idle reviewer whose oldest request has waited
if [ -z "$RR_NO_TMUX" ]; then
  for n in $names; do d=$(dir_of "$n"); oldest=$(ls -tr "$d"/*.md 2>/dev/null | head -1); [ -n "$oldest" ] || continue
    [ "$(age_min "$oldest")" -ge 4 ] || continue; [ "$(idle_reads "$n")" -ge 2 ] || continue
    nf="$MS_STATE_DIR/nudged.$n"; [ $(( $(ms_now) - $(cat "$nf" 2>/dev/null || echo 0) )) -ge 600 ] || continue
    host=$(ms_roster | awk -v s="$n" '$1==s{print $2}'); [ -n "$host" ] || continue
    m="$MS_STATE_DIR/nudge.$n"; printf '%s: %s request(s) waiting in your queue (oldest: %s). Take the oldest first.' "$MS_STEERER" "$(cnt "$d")" "$(basename "$oldest")" > "$m"
    ms_deliver "$n" "$host" "$m" >/dev/null 2>&1 && { ms_now > "$nf"; msg="$msg
 - nudged $n: $(basename "$oldest") waiting $(age_min "$oldest") min"; }
  done
fi
echo "$msg"
