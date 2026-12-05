#!/bin/bash
# The tip rule. Source it and call ms_tip_state "<lines of 'status conclusion' for the CURRENT tip sha's CI runs>"; prints red or ok.
# Red = a COMPLETED failure or timed_out run on the current tip. A run cancelled because the next merge superseded it, a pending run, or no run yet is NOT red
# (merged PRs were green on their own heads); an older tip's failure is not carried forward once the tip moved on.
ms_tip_state() { echo "$1" | grep -qE "^completed (failure|timed_out)" && echo red || echo ok; }
