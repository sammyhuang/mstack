#!/bin/bash
# Pane helpers. Source after common.sh and classify.sh.
# ms_safe_name NAME: session names end up inside shell commands (tmux -t NAME), so only plain names are allowed.
ms_safe_name() { case "$1" in ''|*[!A-Za-z0-9._-]*) return 1;; *) return 0;; esac; }
# ms_panes_host HOST NAME...: one call per host; prints "@@name" then the last lines of each pane
ms_panes_host() { local host=$1; shift; local n s script=""
  for s in "$@"; do ms_safe_name "$s" || continue; script="$script echo @@$s; tmux capture-pane -p -t '$s' 2>/dev/null | tail -16;"; done
  [ -n "$script" ] || return 0
  if ms_is_local "$host"; then bash -c "$script"; else ms_ssh "$host" "export PATH=${MS_REMOTE_PATH:-/usr/local/bin:/opt/homebrew/bin}:\$PATH;$script" 2>/dev/null; fi
}
# ms_pane_of DUMP NAME: cut one session's block out of a dump
ms_pane_of() { echo "$1" | awk -v s="@@$2" '$0==s{f=1;next} /^@@/{f=0} f'; }
# ms_update_clocks NAME PANE: keep the idle-since clock, the idle-read counter and the background-task flag for a session
ms_update_clocks() { local s=$1 p=$2 d="$MS_STATE_DIR"
  if busy "$p"; then echo 0 > "$d/idle.$s"; rm -f "$d/idlesince.$s"
  else local c; c=$(cat "$d/idle.$s" 2>/dev/null || echo 0); echo $((c+1)) > "$d/idle.$s"; [ -f "$d/idlesince.$s" ] || ms_now > "$d/idlesince.$s"; fi
  if has_bg "$p"; then echo 1 > "$d/bg.$s"; else echo 0 > "$d/bg.$s"; fi
}
