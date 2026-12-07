#!/usr/bin/env python3
"""Classify and (optionally) remove git worktrees after a milestone merge.
Usage: worktree-cleanup.py --pr-ref REF --bundle PATH [--keep-path PATH ...] [--merged-heads FILE] [--apply]
Default is a dry run. REF is the merged pull request's head ref (git fetch origin refs/pull/N/head:REF).
Dirty worktrees and those under --keep-path are never touched. Unmerged heads go into a verified bundle first.
WARNING: the bundle holds full history of those branches, which can include secrets committed by mistake. Keep it private, outside the repo.
"""
import argparse, hashlib, re, os, subprocess, sys

def git(*a, cwd=None):
    return subprocess.run(["git", *a], capture_output=True, text=True, cwd=cwd)

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--pr-ref", required=True); ap.add_argument("--bundle", required=True)
    ap.add_argument("--keep-path", action="append", default=[]); ap.add_argument("--merged-heads")
    ap.add_argument("--apply", action="store_true")
    a = ap.parse_args()
    merged = set(open(a.merged_heads).read().split()) if a.merged_heads else set()
    keep = [os.path.realpath(p) for p in a.keep_path]
    wts, cur = [], {}
    for l in git("worktree", "list", "--porcelain").stdout.splitlines():
        if l.startswith("worktree "):
            if cur: wts.append(cur)
            cur = {"path": l[9:]}
        elif l.startswith("HEAD "): cur["head"] = l[5:]
        elif l.startswith("branch "): cur["branch"] = l[7:].replace("refs/heads/", "")
    if cur: wts.append(cur)
    main_wt = os.path.realpath(wts[0]["path"]); wts = wts[1:]
    safe, unm, dirty, kept = [], [], [], []
    for w in wts:
        rp = os.path.realpath(w["path"])
        if any(rp == k or k.startswith(rp + "/") for k in keep): kept.append(w); continue
        if git("-C", w["path"], "status", "--porcelain", "--untracked-files=normal").stdout.strip(): dirty.append(w); continue
        contained = git("merge-base", "--is-ancestor", w["head"], a.pr_ref).returncode == 0
        if contained or w.get("branch") in merged: safe.append(w); continue
        plus = [x for x in git("cherry", a.pr_ref, w["head"]).stdout.splitlines() if x.startswith("+")]
        (unm if plus else safe).append(w)
    print(f"safe {len(safe)} | unmerged (bundle first) {len(unm)} | dirty (left alone) {len(dirty)} | in use {len(kept)}")
    if not a.apply: print("dry run: nothing changed"); return
    refs = []; seen = set(); blocked = []
    for w in unm + dirty:
        rp = os.path.realpath(w["path"])
        r = "refs/archive/milestone/%s-%s" % (re.sub(r"[^A-Za-z0-9._-]", "_", os.path.basename(rp)), hashlib.sha1(rp.encode()).hexdigest()[:8])
        if r in seen or git("show-ref", "--verify", "--quiet", r).returncode == 0:
            blocked.append(w["path"]); continue
        seen.add(r); git("update-ref", r, w["head"]); refs.append(r)
    if refs:
        git("bundle", "create", a.bundle, *refs)
        if git("bundle", "verify", a.bundle).returncode != 0: sys.exit("bundle did not verify: nothing removed")
    removed, failed = 0, []
    for w in safe + unm:
        if w["path"] in blocked: failed.append((os.path.basename(w["path"]), "archive ref already exists, left in place")); continue
        r = git("worktree", "remove", "--force", w["path"])
        if r.returncode == 0: removed += 1
        else: failed.append((os.path.basename(w["path"]), r.stderr.strip()[:80]))
    git("worktree", "prune"); print(f"removed {removed}; not removed: {failed}")
    if failed: sys.exit(1)

main()
