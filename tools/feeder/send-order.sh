#!/bin/bash
# usage: send-order.sh SESSION   sends the text in $MS_STATE_DIR/order-msg.txt to that session (wherever the roster says it lives).
# Always check the pane afterwards: a message to a session that is not there reports nothing.
D=$(dirname "$0"); . "$D/../lib/common.sh"; . "$D/../lib/classify.sh"; . "$D/../lib/panes.sh"; . "$D/../lib/deliver.sh"; ms_load_config || exit 2
s=$1; ms_safe_name "$s" || { echo "send-order: refusing session name '$s': only letters, digits, dot, dash and underscore are allowed" >&2; exit 2; }
host=$(ms_roster | awk -v s="$s" '$1==s{print $2}')
[ -n "$host" ] || { echo "$s is not on the roster"; exit 1; }
f="$MS_STATE_DIR/order-msg.txt"; [ -s "$f" ] || { echo "no order text in $f"; exit 1; }
ms_deliver "$s" "$host" "$f" && echo "$s: sent (check the pane)"
