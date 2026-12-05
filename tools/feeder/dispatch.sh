#!/bin/bash
# usage: dispatch.sh [--dry]
# When a session has been idle long enough, send it the first line of its queue ($MS_QUEUE_DIR/<name>.q), wrapped in the standing rules.
# Idle clocks ($MS_STATE_DIR/idlesince.<name>) and the background-task flag (bg.<name>) are kept by loop.sh. Prints one line per action.
D=$(dirname "$0"); . "$D/../lib/common.sh"; . "$D/../lib/classify.sh"; . "$D/../lib/panes.sh"; . "$D/../lib/deliver.sh"; ms_load_config || exit 2
DRY=0; [ "$1" = "--dry" ] && DRY=1; now=$(ms_now); Q=$MS_QUEUE_DIR
ms_roster | while read -r s host kind; do
  [ "$kind" = steerer ] && continue; [ "$kind" = reviewer ] && continue; ms_safe_name "$s" || continue
  since=$(cat "$MS_STATE_DIR/idlesince.$s" 2>/dev/null || echo "$now"); idle_min=$(( (now - since) / 60 )); last=$(cat "$Q/$s.last" 2>/dev/null || echo 0)
  need=$MS_IDLE_MIN; [ "$(cat "$MS_STATE_DIR/bg.$s" 2>/dev/null)" = 1 ] && need=$MS_IDLE_MIN_BG
  [ "$idle_min" -ge "$need" ] || continue
  [ $(( now - last )) -gt "$MS_DISPATCH_GAP" ] || continue
  item=$(head -1 "$Q/$s.q" 2>/dev/null); left=$(( $(wc -l < "$Q/$s.q" 2>/dev/null || echo 1) - 1 ))
  if [ -z "$item" ]; then echo "QUEUE EMPTY: $s is idle and has NO queued item: give it work"; continue; fi
  if [ $DRY = 1 ]; then echo "[dry] would dispatch to $s: ${item:0:100}"; continue; fi
  msg="$MS_STATE_DIR/dispatch.msg.$s"; ( umask 077; printf "$MS_ORDER_WRAPPER" "$MS_STEERER" "$left" "$item" > "$msg" )
  ms_deliver "$s" "$host" "$msg" >/dev/null 2>&1
  tail -n +2 "$Q/$s.q" > "$Q/$s.q.tmp" && mv "$Q/$s.q.tmp" "$Q/$s.q"
  echo "$now $item" >> "$Q/$s.done"; echo "$now" > "$Q/$s.last"; echo 0 > "$MS_STATE_DIR/idle.$s"; rm -f "$MS_STATE_DIR/idlesince.$s"
  echo "DISPATCHED to $s: ${item:0:110}"
done
