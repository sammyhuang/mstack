#!/bin/bash
# usage: gates.sh   print "PR SHA" for every armed gate whose process is alive (exact: pid file + process check).
. "$(dirname "$0")/../lib/common.sh"; ms_load_config || exit 2
for f in "$MS_STATE_DIR"/gates/*.pid; do [ -f "$f" ] || continue
  pr=$(basename "$f" .pid); read -r pid sha < "$f"
  kill -0 "$pid" 2>/dev/null && ps -p "$pid" -o args= | grep -q "safe-merge.sh $pr " && echo "$pr $sha"
done
exit 0
