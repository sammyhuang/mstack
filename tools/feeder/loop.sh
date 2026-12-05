#!/bin/bash
# usage: loop.sh [stop]
# The fast feeder: every MS_FEED_SECS seconds read the panes of the roster (one ssh per remote host), keep the idle clocks, route reviews, dispatch.
# No GitHub calls here, so it can never be slowed by the API. Prints DISPATCHED / QUEUE EMPTY lines. One instance (pid lock).
D=$(dirname "$0"); . "$D/../lib/common.sh"; . "$D/../lib/classify.sh"; . "$D/../lib/panes.sh"; . "$D/../lib/deliver.sh"; ms_load_config || exit 2
if [ "$1" = stop ]; then p=$(cat "$MS_STATE_DIR/lock.feeder/pid" 2>/dev/null); [ -n "$p" ] && ps -p "$p" -o args= | grep -q "feeder/loop.sh" && kill "$p" && echo "feeder stopped" || echo "feeder not running"; rm -rf "${MS_STATE_DIR:?}/lock.feeder" 2>/dev/null; exit 0; fi
ms_lock feeder || { echo "feeder already running (pid $(cat "$MS_STATE_DIR/lock.feeder/pid"))"; exit 0; }
trap 'ms_unlock feeder' EXIT
while true; do
  ms_roster | awk '{print $2}' | sort -u | while read -r host; do
    names=$(ms_roster | awk -v h="$host" '$2==h && $3!="steerer"{print $1}')
    # shellcheck disable=SC2086
    dump=$(ms_panes_host "$host" $names)
    for s in $names; do p=$(ms_pane_of "$dump" "$s"); [ -z "$p" ] && continue; ms_update_clocks "$s" "$p"; done
  done
  [ -x "$D/../router/route-reviews.sh" ] && "$D/../router/route-reviews.sh" 2>/dev/null | grep '^ - routed' >> "$MS_STATE_DIR/route.log"
  "$D/dispatch.sh" 2>/dev/null | grep -E '^(DISPATCHED|QUEUE EMPTY)' | while read -r l; do
    echo "$(date -u +%H:%MZ) $l" >> "$MS_STATE_DIR/dispatch.log"
    case "$l" in "QUEUE EMPTY"*) k=$(echo "$l" | awk '{print $3}'); f="$MS_STATE_DIR/feeder.empty.$k"
      [ $(( $(ms_now) - $(cat "$f" 2>/dev/null || echo 0) )) -ge 1800 ] && { ms_now > "$f"; echo "FEEDER: $l"; };; esac   # routine dispatches are only logged; an empty queue is what needs the steerer
  done
  sleep "$MS_FEED_SECS"
done
