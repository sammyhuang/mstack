#!/bin/bash
# usage: spend-guard.sh   read the cached estimate and print ALERT (over MS_SPEND_ALERT dollars) or STOP (over MS_SPEND_STOP: stop moving jobs to hosted).
# Exit 0 normally, 2 when over the stop line.
D=$(dirname "$0"); . "$D/../lib/common.sh"; ms_load_config || exit 2
sp=$("$D/hosted-spend-cached.sh" 2>/dev/null | grep -oE 'est \$[0-9.]+' | tr -d 'est $'); [ -n "$sp" ] || { echo "spend: unknown"; exit 0; }
if [ "$(echo "$sp > $MS_SPEND_STOP" | bc)" = 1 ]; then echo "STOP: hosted spend est \$$sp is over \$$MS_SPEND_STOP: stop moving jobs to hosted"; exit 2; fi
if [ "$(echo "$sp > $MS_SPEND_ALERT" | bc)" = 1 ]; then echo "ALERT: hosted spend est \$$sp is over \$$MS_SPEND_ALERT"; exit 0; fi
echo "ok: hosted spend est \$$sp"; exit 0
