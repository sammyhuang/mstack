#!/bin/bash
# usage: hosted-spend-cached.sh   print the cached spend line AT ONCE; when the cache is older than 15 minutes, refresh it in a detached job.
# It never blocks: the full walk takes minutes under load and once stalled a whole watcher loop.
D=$(dirname "$0"); . "$D/../lib/common.sh"; ms_load_config || exit 2
C=${MS_SPEND_CACHE:-$MS_STATE_DIR/hosted-spend.cache}; M="$MS_STATE_DIR/spend-refreshing"
age=99999; [ -f "$C" ] && age=$(( $(ms_now) - $(ms_mtime "$C") ))
[ -d "$M" ] && [ $(( $(date +%s) - $(ms_mtime "$M") )) -gt 1800 ] && rmdir "$M" 2>/dev/null     # a refresh that died must not block the next one forever
if [ $age -ge 900 ] && mkdir "$M" 2>/dev/null; then
  ms_detach "$MS_STATE_DIR/spend-refresh.log" sh -c "\"$D/hosted-spend.sh\" > \"$C.tmp\" 2>/dev/null && mv \"$C.tmp\" \"$C\"; rmdir \"$M\""
fi
[ -f "$C" ] && cat "$C" || echo "hosted minutes: no cache yet (refresh running) est \$0"
