#!/bin/bash
# Runs every tests/test-*.sh offline (fake gh, tmux, ssh on PATH) and prints one total line: "N passed, M failed".
cd "$(dirname "$0")" || exit 2; tp=0; tf=0; bad=0
for t in test-*.sh; do
  out=$(bash "./$t" 2>&1); r=$?; echo "$out" | grep -E "FAIL|tests:"
  p=$(echo "$out" | grep -E " tests: [0-9]+ passed" | tail -1 | sed -E 's/.* tests: ([0-9]+) passed, ([0-9]+) failed.*/\1 \2/'); set -- $p
  tp=$((tp + ${1:-0})); tf=$((tf + ${2:-0})); [ $r -ne 0 ] && bad=1; [ -z "$p" ] && { echo "NO RESULT LINE: $t"; bad=1; }; [ "${1:-0}" -eq 0 ] && { echo "ZERO TESTS RAN: $t"; bad=1; }
done
echo "ALL: $tp passed, $tf failed"; [ $bad -eq 0 ] && [ $tf -eq 0 ]
