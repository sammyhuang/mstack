#!/bin/bash
# input hardening: no fixed /tmp spend file, the configurable remote PATH, hostile session names, the archive tool starts
. "$(dirname "$0")/lib.sh"; S=$T_TMP/state
# 1. lane-events reads the spend file from the private state dir, never a fixed /tmp name
case "$(grep -c '/tmp/hosted-spend' "$T_ROOT/ci/lane-events.sh")" in 0) pass;; *) fail "lane-events still names a fixed /tmp spend file";; esac
printf 'hosted minutes: est $500\n' > "$S/hosted-spend.cache"
out=$("$T_ROOT/ci/lane-events.sh" example/repo 2>&1); case "$out" in *"hosted spend \$500 at/over STOP"*) pass;; *) fail "default spend file not read from MS_STATE_DIR: $out";; esac
rm -f "$S/hosted-spend.cache"; out=$("$T_ROOT/ci/lane-events.sh" example/repo 2>&1); case "$out" in *"hosted spend"*) fail "spend alert without a cache file";; *) pass;; esac
out=$(env -u MS_STATE_DIR MSTACK_CONFIG=/nonexistent "$T_ROOT/ci/lane-events.sh" example/repo 2>&1); case "$out" in *"MS_STATE_DIR"*) pass;; *) fail "no state dir should be an error: $out";; esac
# 2. the remote PATH comes from MS_REMOTE_PATH
echo 'MS_REMOTE_PATH="/opt/example/bin"' >> "$MSTACK_CONFIG"
. "$T_ROOT/lib/common.sh"; . "$T_ROOT/lib/classify.sh"; . "$T_ROOT/lib/panes.sh"; . "$T_ROOT/lib/deliver.sh"; ms_load_config
rm -f "$T_TMP/ssh.log"; ms_pane builder-b host-b >/dev/null; ms_panes_host host-b builder-b >/dev/null; : > "$T_TMP/msg"; echo hi > "$T_TMP/msg"; ms_deliver builder-b host-b "$T_TMP/msg"
eq "all three remote shells use MS_REMOTE_PATH" 3 "$(grep -c 'export PATH=/opt/example/bin:' "$T_TMP/ssh.log")"
eq "collect.py has one default path only" 1 "$(grep -c '/opt/homebrew' "$T_ROOT/collector/collect.py")"
grep -q 'MS_REMOTE_PATH' "$T_ROOT/collector/collect.py" && pass || fail "collect.py ignores MS_REMOTE_PATH"
# 3. hostile session names never reach a shell
for bad in "a'b" "a;b" "a b" 'a$(touch x)b' 'a`b`' "a|b" "a&b" ""; do
  rm -f "$T_TMP/ssh.log"; ms_deliver "$bad" host-b "$T_TMP/msg" 2>/dev/null; rc "ms_deliver refuses [$bad]" 1 $?
  [ ! -e "$T_TMP/ssh.log" ] && pass || fail "ms_deliver sent a hostile name [$bad] over ssh"
  rm -f "$T_TMP/ssh.log"; ms_panes_host host-b "$bad" >/dev/null 2>&1; [ ! -e "$T_TMP/ssh.log" ] && pass || fail "ms_panes_host sent a hostile name [$bad]"
done
printf 'builder-b|host-b|builder|r\n' > "$S/roster.txt"; echo order > "$S/order-msg.txt"
for bad in "builder-b'; touch x; '" 'x$(id)' "a;b" "a b"; do
  rm -f "$T_TMP/ssh.log"; out=$("$T_ROOT/feeder/send-order.sh" "$bad" 2>&1); rc "send-order refuses [$bad]" 2 $?
  case "$out" in *"refusing session name"*) pass;; *) fail "send-order message unclear: $out";; esac
  [ ! -e "$T_TMP/ssh.log" ] && pass || fail "send-order reached ssh with [$bad]"
done
"$T_ROOT/feeder/send-order.sh" builder-b >/dev/null 2>&1; rc "send-order accepts a plain name" 0 $?
out=$("$T_ROOT/feeder/send-order.sh" 2>&1); rc "send-order with no name fails" 2 $?
# the collector skips unsafe names in its remote script
mkdir -p "$T_TMP/cw2"; cp "$T_ROOT/collector/collect.py" "$T_TMP/cw2/"
case "$(grep -c 'SAFE_NAME.match' "$T_TMP/cw2/collect.py")" in 1) pass;; *) fail "collector name filter missing";; esac
# 4. the archive tools start and default to a dry run
for t in dirty-archive worktree-cleanup; do python3 "$T_ROOT/cleanup/$t.py" --help >/dev/null 2>&1; rc "$t --help" 0 $?; done
R=$T_TMP/repo; git init -q "$R" && GIT_AUTHOR_NAME=t GIT_COMMITTER_NAME=t GIT_AUTHOR_EMAIL=t GIT_COMMITTER_EMAIL=t git -C "$R" commit -q --allow-empty -m init
git -C "$R" worktree add -q "$T_TMP/wt-dirty" -b dirty 2>/dev/null; echo x > "$T_TMP/wt-dirty/untracked.txt"
out=$(cd "$R" && python3 "$T_ROOT/cleanup/dirty-archive.py" --archive "$T_TMP/arch" 2>&1); case "$out" in *"dirty worktrees: 1"*"dry run"*) pass;; *) fail "dirty-archive dry run: $out";; esac
[ -d "$T_TMP/wt-dirty" ] && pass || fail "dry run removed a worktree"
# --apply: patch, tar and a verified bundle first, archive folder private, then the worktree goes
out=$(cd "$R" && python3 "$T_ROOT/cleanup/dirty-archive.py" --archive "$T_TMP/arch" --apply 2>&1); case "$out" in *"saved and removed 1"*) pass;; *) fail "dirty-archive apply: $out";; esac
[ -s "$T_TMP/arch/dirty-heads.bundle" ] && [ -s "$T_TMP/arch"/dirty/wt-dirty-*-untracked.tar.gz ] && pass || fail "archive files missing"
eq "archive folder is private" 700 "$(stat -f %Lp "$T_TMP/arch" 2>/dev/null || stat -c %a "$T_TMP/arch")"
[ ! -d "$T_TMP/wt-dirty" ] && pass || fail "worktree not removed after a verified save"
grep -q "keep.*private\|must be kept private" "$T_ROOT/cleanup/dirty-archive.py" && pass || fail "dirty-archive header lacks the secrets warning"
# same folder name under two parents, plus a path with a space and a quote: nothing may overwrite anything
R2=$T_TMP/repo2; git init -q "$R2" && GIT_AUTHOR_NAME=t GIT_COMMITTER_NAME=t GIT_AUTHOR_EMAIL=t GIT_COMMITTER_EMAIL=t git -C "$R2" commit -q --allow-empty -m init
mkdir -p "$T_TMP/p1" "$T_TMP/p2" "$T_TMP/p3"
git -C "$R2" worktree add -q "$T_TMP/p1/same" -b s1 2>/dev/null; git -C "$R2" worktree add -q "$T_TMP/p2/same" -b s2 2>/dev/null
git -C "$R2" worktree add -q "$T_TMP/p3/sp ace" -b s3 2>/dev/null
echo one > "$T_TMP/p1/same/one.txt"; echo two > "$T_TMP/p2/same/two.txt"; echo q > "$T_TMP/p3/sp ace/it's \"q\".txt"
out=$(cd "$R2" && python3 "$T_ROOT/cleanup/dirty-archive.py" --archive "$T_TMP/arch2" --apply 2>&1); rc "same-name worktrees apply" 0 $?
case "$out" in *"saved and removed 3"*) pass;; *) fail "same-name apply: $out";; esac
eq "three distinct patches" 3 "$(ls "$T_TMP/arch2/dirty"/*.patch | wc -l | tr -d ' ')"
eq "three distinct refs" 3 "$(git -C "$R2" for-each-ref refs/archive/dirty | wc -l | tr -d ' ')"
eq "same-name tars hold their own file" "one.txt two.txt" "$(for f in "$T_TMP/arch2"/dirty/same-*-untracked.tar.gz; do tar tzf "$f"; done | sort | tr '\n' ' ' | sed 's/ $//')"
tar tzf "$T_TMP/arch2"/dirty/sp_ace-*-untracked.tar.gz | grep -q "it's \"q\".txt" && pass || fail "odd path not saved"
# a target that already exists: refuse that worktree, leave it in place, exit non-zero
git -C "$R2" worktree add -q "$T_TMP/p1/same" -b s4 2>/dev/null; echo three > "$T_TMP/p1/same/three.txt"
h=$(python3 -c "import hashlib,os,sys;print(hashlib.sha1(os.path.realpath(sys.argv[1]).encode()).hexdigest()[:8])" "$T_TMP/p1/same")
echo keep > "$T_TMP/arch2/dirty/same-$h.patch"
out=$(cd "$R2" && python3 "$T_ROOT/cleanup/dirty-archive.py" --archive "$T_TMP/arch2" --apply 2>&1); rc "existing target refused" 1 $?
[ -d "$T_TMP/p1/same" ] && [ "$(cat "$T_TMP/arch2/dirty/same-$h.patch")" = keep ] && pass || fail "existing target overwritten or worktree removed: $out"
finish hardening
