#!/bin/bash
. "$(dirname "$0")/lib.sh"; . "$T_ROOT/gate/tip-rule.sh"
t() { eq "tip-rule for: $2" "$1" "$(ms_tip_state "$2")"; }
t ok ""; t ok "pending "; t ok "in_progress "; t ok "completed cancelled"; t ok "completed success"; t ok "completed skipped"
t red "completed failure"; t red "completed timed_out"; t red "$(printf 'completed cancelled\ncompleted failure')"; t ok "$(printf 'pending \ncompleted cancelled')"
finish tip-rule
