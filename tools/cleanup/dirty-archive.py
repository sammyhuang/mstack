#!/usr/bin/env python3
"""Save, then remove, worktrees that have uncommitted changes (the ones worktree-cleanup.py leaves alone).
For each: a patch of tracked changes (git diff HEAD --binary), a tar of untracked non-ignored files, and its head in a verified bundle.
WARNING: the archive folder holds patches and untracked files exactly as they were on disk. They can contain secrets
(tokens, .env files, keys). The folder must be kept private (it is created mode 700), never commit or upload it, delete it when no longer needed.
Safety: dry run unless --apply; a worktree is removed only after its patch and tar were written without error and the
bundle of all heads verified. Ignored files are NOT saved. A worktree whose save had an error is left in place.
Usage (run inside the repo): dirty-archive.py --archive DIR --keep-path PATH [--keep-path ...] [--apply]   (default: dry run)"""
import argparse, os, subprocess, sys, tarfile

def git(*a, cwd=None):
    return subprocess.run(["git", *a], capture_output=True, text=True, cwd=cwd)

ap = argparse.ArgumentParser(); ap.add_argument("--archive", required=True); ap.add_argument("--keep-path", action="append", default=[]); ap.add_argument("--apply", action="store_true")
a = ap.parse_args()
keep = [os.path.realpath(os.path.expanduser(p)) for p in a.keep_path]
wts, cur = [], {}
for l in git("worktree", "list", "--porcelain").stdout.splitlines():
    if l.startswith("worktree "):
        if cur: wts.append(cur)
        cur = {"path": l[9:]}
    elif l.startswith("HEAD "): cur["head"] = l[5:]
    elif l.startswith("locked"): cur["locked"] = l
if cur: wts.append(cur)
main = os.path.realpath(wts[0]["path"]); wts = wts[1:]
d = os.path.join(a.archive, "dirty")
todo = []
for w in wts:
    rp = os.path.realpath(w["path"])
    if any(rp == k or k.startswith(rp + "/") for k in keep) or w.get("locked"): continue
    st = git("-C", w["path"], "status", "--porcelain", "--untracked-files=normal").stdout.strip()
    if st: todo.append((w, st.splitlines()))
print(f"dirty worktrees: {len(todo)}")
for w, st in todo: print("  %-28s %2d changes" % (os.path.basename(w["path"]), len(st)))
if not a.apply: print("dry run"); sys.exit(0)
os.makedirs(d, exist_ok=True, mode=0o700); os.chmod(a.archive, 0o700); os.chmod(d, 0o700)
os.umask(0o077)
refs = []; ok = []; fail = []
for w, st in todo:
    n = os.path.basename(w["path"]); p = w["path"]
    dr = git("-C", p, "diff", "HEAD", "--binary")
    if dr.returncode != 0: fail.append((n, "diff failed")); continue
    open(os.path.join(d, n + ".patch"), "w").write(dr.stdout)
    un = [l[3:] for l in st if l.startswith("??")]
    bad = False
    with tarfile.open(os.path.join(d, n + "-untracked.tar.gz"), "w:gz") as t:
        for f in un:
            try: t.add(os.path.join(p, f), arcname=f)
            except Exception as e: bad = True; fail.append((n, "untracked file not saved: %s" % f))
    if bad: continue
    open(os.path.join(d, n + ".status.txt"), "w").write("head %s\n%s\n" % (w["head"], "\n".join(st)))
    r = "refs/archive/dirty/" + n; git("update-ref", r, w["head"]); refs.append(r); ok.append(w)
b = os.path.join(a.archive, "dirty-heads.bundle")
if not todo: print("nothing to do"); sys.exit(0)
if not refs: print("nothing saved; not removed %s" % fail); sys.exit(1)
if git("bundle", "create", b, *refs).returncode != 0: sys.exit("bundle create failed: nothing removed")
if git("bundle", "verify", b).returncode != 0: sys.exit("bundle did not verify: nothing removed")
rem = 0
for w in ok:
    r = git("worktree", "remove", "--force", w["path"])
    if r.returncode == 0: rem += 1
    else: fail.append((os.path.basename(w["path"]), r.stderr.strip()[:80]))
git("worktree", "prune"); print(f"saved and removed {rem}; not removed {fail}")
