#!/bin/bash
# Test helpers. Source: . "$(dirname "$0")/lib.sh"; use ok/no/eq, finish NAME.
T_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd); T_PASS=0; T_FAIL=0
T_TMP=$(mktemp -d "${TMPDIR:-/tmp}/mstack-test.XXXXXX"); trap 'rm -rf "$T_TMP"' EXIT
export PATH="$T_ROOT/tests/fakebin:$PATH"
export MSTACK_CONFIG="$T_TMP/config.sh"
cat > "$MSTACK_CONFIG" <<CFG
. "$T_ROOT/config.example.sh"
MS_STATE_DIR="$T_TMP/state"; MS_QUEUE_DIR="\$MS_STATE_DIR/queues"; MS_ROSTER="\$MS_STATE_DIR/roster.txt"
MS_REVIEW_ROOT="$T_TMP/reviews"; MS_REVIEW_DONE_DIRS="\$MS_REVIEW_ROOT/done"; MS_REVIEW_REMOTE_DONE=""
MS_IGNORE_BRANCHES="\$MS_STATE_DIR/ignore-branches.txt"; MS_GATE_POLL=0; MS_PASTE_PAUSE=0; MS_FLAKE_REGISTRY="\$MS_STATE_DIR/known-flakes.txt"; MS_LANE_PRIORITY="\$MS_STATE_DIR/lane-priority.txt"
ms_ssh() { echo "FAKE-SSH \$*" >> "$T_TMP/ssh.log"; return 0; }
CFG
export FAKE="$T_TMP/fake"; mkdir -p "$FAKE" "$T_TMP/state/queues" "$T_TMP/reviews/done"
pass() { T_PASS=$((T_PASS+1)); }
fail() { T_FAIL=$((T_FAIL+1)); echo "FAIL: $*"; }
# eq NAME EXPECTED ACTUAL
eq() { [ "$2" = "$3" ] && pass || fail "$1: expected '$2' got '$3'"; }
# rc NAME EXPECTED_RC ACTUAL_RC
rc() { [ "$2" = "$3" ] && pass || fail "$1: expected exit $2 got $3"; }
finish() { echo "$1 tests: $T_PASS passed, $T_FAIL failed"; [ "$T_FAIL" -eq 0 ]; }
