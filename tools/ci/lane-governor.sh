#!/bin/bash
# usage: lane-governor.sh [--dry]
# CI hands queued jobs to a scarce lane (for example the few self-hosted runners of one operating system) in no useful order. This keeps only
# (free slots + 1) of that lane's jobs waiting, chosen by the priority file (branch names, most important first), parks the rest (cancelling their
# run ONLY when no other job of it is active), and brings parked runs back in priority order. A parked leg shows as a red "merge gate" check:
# that is by design, not a failure; the gate is re-armed when the leg runs again. MS_LANE_JOB_RE empty = no governor.
D=$(dirname "$0"); . "$D/../lib/common.sh"; ms_load_config || exit 2
[ -n "$MS_LANE_JOB_RE" ] || exit 0
R=$MS_REPO; DRY=0; [ "$1" = "--dry" ] && DRY=1; PK="$MS_STATE_DIR/lane-parked.txt"; touch "$PK"; touch "$MS_LANE_PRIORITY"
prio=$(python3 -c 'import json,sys; print(json.dumps([l.strip() for l in open(sys.argv[1]) if l.strip()]))' "$MS_LANE_PRIORITY")
prs=$(ms_gh pr list -R "$R" --state open --json number,headRefName,headRefOid 2>/dev/null)
jobs=$( for s in queued in_progress; do ms_gh api "repos/$R/actions/runs?status=$s&per_page=40" --jq ".workflow_runs[]|select(.name==\"$MS_CI_WORKFLOW\")|\"\(.id) \(.head_branch)\"" 2>/dev/null; done | sort -u | while read -r id br; do
  ms_gh api "repos/$R/actions/runs/$id/jobs?per_page=100" 2>/dev/null | jq -c --arg id "$id" --arg br "$br" --arg re "$MS_LANE_JOB_RE" '[.jobs[]|select(.name|test($re))|select(.status=="queued" or .status=="in_progress")] as $w | if ($w|length)==0 then empty else {run:($id|tonumber),branch:$br,status:$w[0].status,other_active:([.jobs[]|select((.name|test($re))|not)|select((.name|test("merge gate"))|not)|select(.status=="queued" or .status=="in_progress")]|length>0)} end'; done | jq -s '.' )
parked=$(python3 -c '
import json,sys
out=[]
for l in open(sys.argv[1]):
    p=l.split()
    if len(p)==2: out.append({"run":int(p[0]),"branch":p[1]})
print(json.dumps(out))' "$PK")
printf '{"cap":%s,"prio":%s,"jobs":%s,"parked":%s}' "$MS_LANE_CAP" "$prio" "${jobs:-[]}" "$parked" | python3 "$D/lane-sched.py" | while read -r act run br; do
  num=$(echo "$prs" | jq -r --arg b "$br" '.[]|select(.headRefName==$b)|.number' | head -1)
  case $act in
   CANCEL) if [ $DRY = 1 ]; then echo "[dry] park run $run ($br)"; else ms_gh run cancel "$run" -R "$R" >/dev/null 2>&1 && echo "$run $br" >> "$PK" && echo "LANE-PARK run $run $br (#${num:-?}): waits for a runner slot; the queue keeps only the top-priority jobs"; fi;;
   UNPARK) if [ $DRY = 1 ]; then echo "[dry] unpark run $run ($br)"; else
       grep -v "^$run " "$PK" > "$PK.tmp"; mv "$PK.tmp" "$PK"
       if [ -z "$num" ] || [ "$br" = "$MS_INTEGRATION_BRANCH" ]; then echo "LANE-DROP run $run $br: PR closed/moved or an integration-branch run (not unparked)"; continue; fi
       rsha=$(ms_gh api "repos/$R/actions/runs/$run" --jq .head_sha 2>/dev/null); psha=$(echo "$prs" | jq -r --arg b "$br" '.[]|select(.headRefName==$b)|.headRefOid' | head -1)
       if [ -n "$rsha" ] && [ -n "$psha" ] && [ "$rsha" != "$psha" ]; then echo "LANE-DROP run $run $br (#$num): run is for an old head ${rsha:0:8}, PR head is ${psha:0:8} (not unparked)"; continue; fi
       ms_gh run rerun "$run" -R "$R" --failed >/dev/null 2>&1 && { a="$MS_STATE_DIR/gates/$num.args"; [ -f "$a" ] && { read -r gsha gvf < "$a"; "$D/../gate/arm-gate.sh" "$num" "$gsha" "$gvf" >/dev/null; }; echo "LANE-UNPARK run $run $br (#$num): a slot is free; gate re-armed"; }; fi;;
  esac
done
