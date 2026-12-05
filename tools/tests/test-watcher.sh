#!/bin/bash
# the watcher's per-session checks, event dedupe, verdict scan, ready-branch finder and selftest, all offline
. "$(dirname "$0")/lib.sh"; S=$T_TMP/state
cat >> "$MSTACK_CONFIG" <<CFG
MS_REVIEWERS="reviewer-1:pA"; MS_REVIEW_ROOT="$T_TMP/rev"; MS_REVIEW_DONE_DIRS="$T_TMP/rev/done"; MS_REPO_DIR="$T_TMP/clone"; MS_INTEGRATION_BRANCH="integration"
CFG
printf 'steerer-1|host-a|steerer|s\nbuilder-a|host-a|builder|b\nreviewer-1|host-a|reviewer|r\n' > "$S/roster.txt"
. "$T_ROOT/watcher/watch.sh"      # sourced: only the functions load
export MS_NOW=5000000
has() { case "$ev" in *"$1"*) pass;; *) fail "$2: expected '$1' in events: $ev";; esac; }
hasnt() { case "$ev" in *"$1"*) fail "$2: unexpected '$1' in events: $ev";; *) pass;; esac; }
fresh() { ev=""; fleet=""; : > "$SEEN"; rm -f "$S"/sig.* "$S"/idlesince.* "$MS_QUEUE_DIR"/*.q; }
# emit: once per key, again after the cooldown
fresh; emit k1 "first" 100; emit k1 "again" 100; eq "emit dedupes by key" 1 "$(echo "$ev" | grep -c first)"; eq "no second line within the cooldown" 0 "$(echo "$ev" | grep -c again)"
MS_NOW=$((MS_NOW+200)); ev=""; emit k1 "again" 100; has "again" "emit repeats after the cooldown"; MS_NOW=5000000
# sessions
fresh; check_session builder-a builder ""; has "NO PANE for builder-a" "unreadable pane"
fresh; check_session builder-a builder "$(printf '✻ Burrowing… (2h 5m 1s · ↓ 3k tokens)\n  ⏵⏵ bypass permissions on · esc to interrupt')"; has "LONG TURN: builder-a has run 125 min" "long turn"; case "$fleet" in *"builder-a=run(125m)"*) pass;; *) fail "fleet state of a running session: $fleet";; esac
fresh; check_session builder-a builder "$(printf '✻ Working… (5m 2s · ↓ 3k tokens)\n  esc to interrupt')"; hasnt "LONG TURN" "a 5-minute turn is normal"
fresh; P1="$(printf '✻ Working… (5m 2s · ↓ 3k tokens)\n  esc to interrupt')"; P2="$(printf '✻ Working… (45m 9s · ↓ 3k tokens)\n  esc to interrupt')"
check_session builder-a builder "$P1"; MS_NOW=$((MS_NOW+1800)); ev=""; check_session builder-a builder "$P2"; has "NO PROGRESS: builder-a" "a busy screen that only changes its timers"; MS_NOW=5000000
fresh; check_session builder-a builder "$(printf 'working on it\n✻ Working… (1m 2s · ↓ 3k tokens)\n  esc to interrupt')"; MS_NOW=$((MS_NOW+1800)); ev=""; check_session builder-a builder "$(printf 'a NEW line of output\n✻ Working… (31m 2s · ↓ 4k tokens)\n  esc to interrupt')"; hasnt "NO PROGRESS" "a changing screen is progress"; MS_NOW=5000000
fresh; check_session builder-a builder "$(printf 'context: 91%% (900k/1M)\n❯ \n')"; has "CONTEXT HIGH: builder-a is at 91%" "context"
fresh; check_session builder-a builder "$(printf 'I am waiting on steerer-1'"'"'s decision about the port.\n❯ \n')"; has "ASKS ME: builder-a" "a session asking the steerer"
fresh; check_session builder-a builder "$(printf 'steerer-1 NEXT ITEM (auto-dispatch): waiting for your review is not a question\n❯ \n')"; hasnt "ASKS ME" "the steerer's own order text is not a question"
fresh; check_session builder-a builder "$(printf 'Do you want to proceed? (y/n)\n')"; has "APPROVAL PROMPT" "approval prompt"
# idle: only long idle WITH work waiting is worth saying
fresh; echo "item" > "$MS_QUEUE_DIR/builder-a.q"; echo $((MS_NOW-300)) > "$S/idlesince.builder-a"; check_session builder-a builder "$(printf '❯ \n  ⏵⏵ bypass permissions on')"; hasnt "IDLE:" "5 idle minutes is feeder lag, not news"
fresh; echo "item" > "$MS_QUEUE_DIR/builder-a.q"; echo $((MS_NOW-1200)) > "$S/idlesince.builder-a"; check_session builder-a builder "$(printf '❯ \n  ⏵⏵ bypass permissions on')"; has "IDLE: builder-a has been idle 20 min with work waiting" "long idle with work"
fresh; echo $((MS_NOW-1200)) > "$S/idlesince.builder-a"; check_session builder-a builder "$(printf '❯ \n  ⏵⏵ bypass permissions on')"; hasnt "IDLE:" "idle with nothing queued is fine"
# verdicts from done files; the request template never counts
mkdir -p "$T_TMP/rev/done"; H=1111111111111111111111111111111111111111; B=2222222222222222222222222222222222222222
printf 'reviewer-1 review (%s): READY\nreviewer-1 review (%s): BLOCKING\nVerdict first line: `reviewer-1 review (%s): READY|BLOCKING`\n' $H $B $H > "$T_TMP/rev/done/a.md"
eq "verdict scan" "$H READY;$B BLOCKING;" "$(verdicts | sort | tr '\n' ';')"
# ready branches: READY, unmerged, no PR; never a merged branch, a BLOCKING one, one with a PR, an ignored one, or a part of a batch
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@localhost GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@localhost
git init -q --bare "$T_TMP/origin.git"; git clone -q "$T_TMP/origin.git" "$T_TMP/clone" 2>/dev/null; cd "$T_TMP/clone"; git checkout -q -b integration; echo 0 > f; git add f; git commit -q -m base; git push -q origin integration
mkb() { git checkout -q -b "$1" integration; echo "$1" > "$1.txt" 2>/dev/null || { mkdir -p "$(dirname "$1")"; echo x > "$1.txt"; }; git add -A; git commit -q -m "$1"; git push -q origin "$1"; git rev-parse HEAD; git checkout -q integration; }
SA=$(mkb feat-a); SB=$(mkb feat-blocked); SC=$(mkb feat-haspr); SD=$(mkb feat-ignored); SM=$(mkb feat-merged); SP=$(mkb part-y)
git merge -q --no-ff -m merge feat-merged; git push -q origin integration
git checkout -q -b batch/x integration; git merge -q --no-ff -m "batch" part-y; git push -q origin batch/x; SX=$(git rev-parse HEAD); git checkout -q integration; git fetch -q origin
printf '%s READY\n%s BLOCKING\n%s READY\n%s READY\n%s READY\n%s READY\n%s READY\n' $SA $SB $SC $SD $SM $SP $SX > "$T_TMP/v.txt"; echo "7 $SC OPEN" > "$T_TMP/prs.txt"; echo "feat-ignored" > "$S/ignore-branches.txt"
out=$("$T_ROOT/watcher/ready-branches.sh" "$T_TMP/v.txt" "$T_TMP/prs.txt" | awk '{print $1}' | sort | tr '\n' ' '); eq "ready branches" "batch/x feat-a " "$out"
cd "$T_ROOT"
# the selftest runs and prints its sections (fake gh and tmux)
out=$(MSTACK_CONFIG="$MSTACK_CONFIG" bash "$T_ROOT/watcher/watch.sh" --selftest 2>&1); rc "selftest exit" 0 $?; case "$out" in *"verdicts(count)"*"gates:"*) pass;; *) fail "selftest output: $out";; esac
# only one watcher at a time
ms_lock watcher && pass || fail "first lock"; ( ms_lock watcher ) && fail "second watcher must be refused" || pass; ms_unlock watcher
finish watcher
