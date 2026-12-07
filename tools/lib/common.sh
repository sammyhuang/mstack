#!/bin/bash
# Shared helpers. Source this file: . "$(dirname "$0")/../lib/common.sh"   (bash 3.2 safe: no associative arrays)
MS_ROOT=${MS_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}
ms_load_config() {
  local c=${MSTACK_CONFIG:-}
  [ -z "$c" ] && [ -f "$MS_ROOT/config.sh" ] && c="$MS_ROOT/config.sh"
  [ -z "$c" ] && [ -f "$HOME/.config/mstack/config.sh" ] && c="$HOME/.config/mstack/config.sh"
  [ -n "$c" ] || { echo "mstack: no config: copy tools/config.example.sh to tools/config.sh or set MSTACK_CONFIG" >&2; return 1; }
  # shellcheck disable=SC1090
  . "$c"
  mkdir -p "$MS_STATE_DIR" "$MS_QUEUE_DIR" "$MS_STATE_DIR/gates" 2>/dev/null; chmod 700 "$MS_STATE_DIR" 2>/dev/null
  return 0
}
ms_now() { echo "${MS_NOW:-$(date +%s)}"; }
# every NAME SECONDS: true (and records the time) when SECONDS have passed since it was last true
ms_every() { local f="$MS_STATE_DIR/last.$1"; [ $(( $(ms_now) - $(cat "$f" 2>/dev/null || echo 0) )) -ge "$2" ] && { ms_now > "$f"; return 0; }; return 1; }
# gh with a hard time limit so one hung API call cannot stall a loop
ms_gh() { perl -e 'alarm 45; exec @ARGV' gh "$@"; }
# run a command in its own session so restarting the watcher cannot kill it; sets MS_DETACHED_PID. usage: ms_detach LOGFILE cmd args...
ms_detach() { local log=$1; shift; perl -MPOSIX -e 'POSIX::setsid(); open(STDIN,"</dev/null"); exec @ARGV' -- "$@" >"$log" 2>&1 & MS_DETACHED_PID=$!; }
# pid lock: ms_lock NAME -> 0 if acquired; 1 if a live owner holds it. A dead or foreign owner's lock is replaced.
ms_lock() {
  local d="$MS_STATE_DIR/lock.$1" op
  if mkdir "$d" 2>/dev/null; then echo $$ > "$d/pid"; return 0; fi
  op=$(cat "$d/pid" 2>/dev/null)
  if [ -n "$op" ] && kill -0 "$op" 2>/dev/null; then return 1; fi
  rm -rf "${d:?}"; mkdir "$d" 2>/dev/null && echo $$ > "$d/pid"
}
ms_unlock() { local d="$MS_STATE_DIR/lock.$1"; [ "$(cat "$d/pid" 2>/dev/null)" = "$$" ] && rm -rf "${d:?}"; return 0; }
# a short-lived mutual exclusion directory that must expire (a restart can orphan it): ms_mutex NAME MAXAGE_SECONDS
ms_mutex_take() {
  local d="$MS_STATE_DIR/mutex.$1" max=${2:-90} tries=0
  while ! mkdir "$d" 2>/dev/null; do
    [ -d "$d" ] && [ $(( $(date +%s) - $(ms_mtime "$d") )) -gt "$max" ] && rmdir "$d" 2>/dev/null
    tries=$((tries+1)); [ $tries -gt $((max+5)) ] && return 1; sleep 1
  done; return 0
}
ms_mutex_drop() { rmdir "$MS_STATE_DIR/mutex.$1" 2>/dev/null; return 0; }
# file modification time in epoch seconds (macOS and Linux)
ms_mtime() { stat -f %m "$1" 2>/dev/null || stat -c %Y "$1"; }
# roster: lines "name|host|kind|role" -> ms_roster [kind]  prints "name host kind"
ms_roster() { [ -f "$MS_ROSTER" ] || return 0; awk -F'|' -v k="${1:-}" '!/^#/ && NF>=3 && (k=="" || $3==k){print $1" "$2" "$3}' "$MS_ROSTER"; }
ms_is_local() { [ "$1" = "$MS_LOCAL_HOST" ]; }
# the last N lines of a session's pane, wherever it lives
ms_pane() { local name=$1 host=$2 n=${3:-16}
  if ms_is_local "$host"; then tmux capture-pane -p -t "$name" 2>/dev/null | tail -"$n"
  else ms_ssh "$host" "export PATH=${MS_REMOTE_PATH:-/usr/local/bin:/opt/homebrew/bin}:\$PATH; tmux capture-pane -p -t '$name' 2>/dev/null | tail -$n" 2>/dev/null; fi
}
