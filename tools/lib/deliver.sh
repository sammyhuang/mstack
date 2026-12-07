#!/bin/bash
# ms_deliver NAME HOST MSGFILE: paste a message into a session and press Enter. Source after common.sh and panes.sh.
# Same host: the terminal multiplexer directly. Other host: one ssh call, serialized by a mutex that expires (a restart can orphan it).
ms_deliver() { local s=$1 host=$2 f=$3
  ms_safe_name "$s" || { echo "ms_deliver: unsafe session name" >&2; return 1; }
  if ms_is_local "$host"; then
    tmux send-keys -t "$s" C-u; tmux load-buffer "$f"; tmux paste-buffer -t "$s"; sleep "${MS_PASTE_PAUSE:-1}"; tmux send-keys -t "$s" Enter
  else
    ms_mutex_take order 90 || { echo "ms_deliver: could not take the order mutex" >&2; return 1; }
    ms_ssh "$host" "export PATH=${MS_REMOTE_PATH:-/usr/local/bin:/opt/homebrew/bin}:\$PATH; tmux send-keys -t '$s' C-u && tmux load-buffer -b so_$s - && tmux paste-buffer -p -d -b so_$s -t '$s' && sleep 1 && tmux send-keys -t '$s' Enter" < "$f"
    local r=$?; ms_mutex_drop order; return $r
  fi
}
