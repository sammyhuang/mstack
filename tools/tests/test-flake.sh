#!/bin/bash
# the flake rule: one automatic rerun, only when EVERY failed job failed only on registered flakes; never twice; never for a non-test failure
. "$(dirname "$0")/lib.sh"
REG=$T_TMP/state/known-flakes.txt
printf '# registry\nthe_flaky_one|#101|timing\nthe_other_flaky|#102|port\n' > "$REG"
m() { printf '%s' "$1" | python3 "$T_ROOT/ci/flake-match.py" "$REG"; }
case "$(m '{"failed":["the_flaky_one"],"has_unnamed_failure":false}')" in "KNOWN #101") pass;; *) fail "one registered flake";; esac
case "$(m '{"failed":["the_flaky_one","the_other_flaky"],"has_unnamed_failure":false}')" in "KNOWN #101,#102") pass;; *) fail "two registered flakes";; esac
case "$(m '{"failed":["the_flaky_one","a_real_failure"],"has_unnamed_failure":false}')" in UNKNOWN*"a_real_failure"*) pass;; *) fail "one unregistered test must stop it";; esac
case "$(m '{"failed":["the_flaky_one"],"has_unnamed_failure":true}')" in UNKNOWN*) pass;; *) fail "a failure without a test name must stop it";; esac
case "$(m '{"failed":[],"has_unnamed_failure":false}')" in UNKNOWN*) pass;; *) fail "no failing test found";; esac
# the whole script, with a fake gh
setup() { rm -f "$FAKE"/* "$T_TMP/state"/flake-rerun.done.*; echo "completed 1 abcdef1234567890" > "$FAKE/runinfo"
  printf 'build and test (linux)|https://example.invalid/o/r/actions/runs/55/job/9\nmerge gate|https://example.invalid/o/r/actions/runs/55/job/10\n' > "$FAKE/checks"
  echo "2026-01-01T00:00:00Z test the_flaky_one ... FAILED" > "$FAKE/joblog"; }
setup; out=$("$T_ROOT/ci/flake-rerun.sh" 7); case "$out" in AUTO-RERUN*"#101"*) pass;; *) fail "registered flake should rerun: $out";; esac
[ -f "$FAKE/rerun.log" ] && grep -q -- "--failed" "$FAKE/rerun.log" && pass || fail "no rerun of the failed jobs"; [ -f "$FAKE/comment.log" ] && pass || fail "no documented cause posted"
out=$("$T_ROOT/ci/flake-rerun.sh" 7); eq "never a second rerun of the same run" "" "$out"
setup; echo "2026-01-01T00:00:00Z test something_real ... FAILED" > "$FAKE/joblog"; out=$("$T_ROOT/ci/flake-rerun.sh" 7); eq "an unregistered test is not rerun" "" "$out"; [ ! -f "$FAKE/rerun.log" ] && pass || fail "reran an unregistered failure"
setup; echo "completed 2 abcdef1234567890" > "$FAKE/runinfo"; out=$("$T_ROOT/ci/flake-rerun.sh" 7); eq "attempt 2 is a human's call" "" "$out"
setup; echo "in_progress 1 abcdef1234567890" > "$FAKE/runinfo"; out=$("$T_ROOT/ci/flake-rerun.sh" 7); eq "an unfinished run is left alone" "" "$out"
setup; printf 'lint|https://example.invalid/o/r/actions/runs/55/job/9\n' > "$FAKE/checks"; out=$("$T_ROOT/ci/flake-rerun.sh" 7); eq "a lint failure is never a flake" "" "$out"
setup; out=$("$T_ROOT/ci/flake-rerun.sh" 7 --dry); case "$out" in "[dry] would AUTO-RERUN"*) pass;; *) fail "dry run: $out";; esac; [ ! -f "$FAKE/rerun.log" ] && pass || fail "dry run reran"
finish flake
