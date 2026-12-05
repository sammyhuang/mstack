#!/bin/bash
# the pane classifier (busy, turn_min, turn_tok, has_bg)
. "$(dirname "$0")/lib.sh"; . "$T_ROOT/lib/classify.sh"
chk() { got=$(busy "$3" && echo busy || echo idle); eq "$2" "$1" "$got"; }
chk idle "finished turn summary" "$(printf '✻ Cooked for 9s · done 8:25 PM\n────\n❯ \n────\n  ⏵⏵ bypass permissions on · 3 shells · ← 2 agents · ↓ to manage')"
chk idle "finished turn churned" "$(printf '✻ Churned for 11s · done 6:46 AM\n  ⏵⏵ bypass permissions on (shift+tab to cycle) · ← 1 agent')"
chk busy "running spinner" "$(printf '✻ Burrowing… (31m 8s · ↓ 8.5k tokens · thinking)\n❯ \n  ⏵⏵ bypass permissions on · 3 bashes · esc to interrupt')"
chk busy "long spinner" "$(printf '✽ Lollygagging… (7h 49m 6s · ↓ 29.1k tokens)\n  ⏵⏵ bypass permissions on · esc to interrupt')"
chk busy "other agent UI running" "$(printf ' Never Ask  model thinking: max  [1 agent running]  …/work')"
chk idle "prose 'no subagents running' in an idle reply must not count" "$(printf '⏺ Noted. I have no subagents running.\n✻ Worked for 1s · done 11:27 AM\n❯ \n  ⏵⏵ bypass permissions on (shift+tab to cycle) · ← 1 agent')"
chk idle "other agent UI idle prompt" "$(printf ' ╭──╮\n │ > │\n ╰──╯\n Never Ask  model thinking: max  …/work')"
chk busy "braille spinner" "$(printf ' ⠋ Working…\n  Running a command')"
eq "turn_min 7h49m" 469 "$(turn_min '✽ Lollygagging… (7h 49m 6s · ↓ 29.1k tokens)')"
eq "turn_min 31m" 31 "$(turn_min '✻ Burrowing… (31m 8s · ↓ 8.5k tokens)')"
eq "turn_tok" 29100 "$(turn_tok '(7h 49m 6s · ↓ 29.1k tokens)')"
has_bg "$(printf 'x\n  ⏵⏵ bypass permissions on · 3 shells, 2 monitors')" && pass || fail "has_bg shells"
has_bg "$(printf 'x\n  ⏵⏵ bypass permissions on')" && fail "has_bg false positive" || pass
finish busy-classifier
