#!/bin/bash
# the scarce-lane scheduler: only (free slots + 1) jobs wait, by priority; never touch a running job; a run with other active legs is not cancelled
. "$(dirname "$0")/lib.sh"
# sched CAP PRIO_CSV JOBS PARKED   jobs: run:branch:status:other_active (space separated); parked: run:branch (space separated)
sched() { python3 - "$@" <<'PY' | python3 "$T_ROOT/ci/lane-sched.py" | tr '\n' ';'
import sys, json
cap, prio, jobs, parked = sys.argv[1:5]
J = []
for j in jobs.split():
    r, b, s, o = j.split(":"); J.append({"run": int(r), "branch": b, "status": s, "other_active": o == "true"})
P = [{"run": int(p.split(":")[0]), "branch": p.split(":")[1]} for p in parked.split()]
print(json.dumps({"cap": int(cap), "prio": [x for x in prio.split(",") if x], "jobs": J, "parked": P}))
PY
}
eq "two running, three waiting: one may wait; the other two are parked" "CANCEL 12 low;CANCEL 13 lower;" "$(sched 2 top,mid,low,lower "1:a:in_progress:false 2:b:in_progress:false 11:top:queued:false 12:low:queued:false 13:lower:queued:false" "")"
eq "a free slot lets two wait" "" "$(sched 2 "" "1:a:in_progress:false 11:x:queued:false 12:y:queued:false" "")"
eq "a run with other legs active is never cancelled" "" "$(sched 2 "" "1:a:in_progress:false 2:b:in_progress:false 11:x:queued:true 12:y:queued:true" "")"
eq "room for exactly one: the best parked run returns" "UNPARK 5 top;" "$(sched 1 top,low "1:a:in_progress:false" "6:low 5:top")"
eq "room for two: both return in priority order" "UNPARK 5 top;UNPARK 6 low;" "$(sched 2 top,low "" "6:low 5:top")"
eq "no room while the queue is full" "" "$(sched 1 "" "1:a:in_progress:false 11:x:queued:false" "6:low")"
eq "unknown branches rank last" "CANCEL 12 unknown;" "$(sched 1 known "1:a:in_progress:false 11:known:queued:false 12:unknown:queued:false" "")"
eq "never touch a running job" "" "$(sched 1 "" "1:a:in_progress:false 2:b:in_progress:false" "")"
# the governor script, with nothing queued, prints nothing and exits 0 (fake gh answers nothing)
echo 'MS_LANE_JOB_RE="lane-job"' >> "$MSTACK_CONFIG"; out=$("$T_ROOT/ci/lane-governor.sh" --dry 2>&1); rc "governor smoke exit" 0 $?; eq "governor smoke output" "" "$out"
finish lane
