#!/bin/bash
# usage: run.sh [PORT]   start the session collector, the CI collector and a read-only static server for web/.
# SAFETY: the page has NO LOGIN. It binds to 127.0.0.1 only, plus ONE extra address if config.json sets "web_bind_extra" (use your private-network
# address, never 0.0.0.0). Session screen text and queue text are hidden unless you set show_detail / show_queue_head. config.json is not served.
# Processes are tracked by pid file in the state dir; stop with: run.sh stop
D=$(cd "$(dirname "$0")" && pwd); . "$D/../lib/common.sh"; ms_load_config || exit 2
CFGF=${MS_COLLECTOR_CONFIG:-$D/config.json}; [ -f "$CFGF" ] || { echo "no $CFGF: copy config.example.json to config.json and edit it"; exit 1; }
export MS_STATE_DIR MS_REMOTE_PATH MS_COLLECTOR_CONFIG="$CFGF"; P="$MS_STATE_DIR/collector"; mkdir -p "$P"
if [ "$1" = stop ]; then for f in "$P"/*.pid; do [ -f "$f" ] || continue; p=$(cat "$f"); ps -p "$p" -o args= | grep -qE "collect(_ci)?\.py|http\.server" && kill "$p" && echo "stopped $(basename "$f" .pid)"; rm -f "$f"; done; exit 0; fi
PORT=${1:-8787}; EXTRA=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("web_bind_extra",""))' "$CFGF")
alive() { [ -f "$P/$1.pid" ] && kill -0 "$(cat "$P/$1.pid")" 2>/dev/null; }
start() { n=$1; shift; alive "$n" && return 0; ms_detach "$P/$n.log" "$@"; echo "$MS_DETACHED_PID" > "$P/$n.pid"; }
start collect python3 "$D/collect.py"; start collect_ci python3 "$D/collect_ci.py"
SERVE=$(mktemp -d "$P/serve.XXXXXX"); ln -s "$D"/web/* "$SERVE"/     # serve only web/ (never config.json)
start server-local python3 -m http.server "$PORT" --bind 127.0.0.1 --directory "$SERVE"
[ -n "$EXTRA" ] && start server-extra python3 -m http.server "$PORT" --bind "$EXTRA" --directory "$SERVE"
echo "dashboard: http://127.0.0.1:$PORT/   (no login: keep it on this machine or your private network)"
