#!/usr/bin/env python3
"""Save, then remove, worktrees that have uncommitted changes (the ones worktree-cleanup.py leaves alone).
For each: a patch of tracked changes (git diff HEAD --binary), a tar of untracked non-ignored files, and its head in a verified bundle.
WARNING: the archive folder holds patches and untracked files exactly as they were on disk. They can contain secrets
(tokens, .env files, keys). The folder must be kept private (it is created mode 700), never commit or upload it, delete it when no longer needed.
Safety: dry run unless --apply; a worktree is removed only after its patch and tar were written without error and the
bundle of all heads verified. Ignored files are NOT saved. A worktree whose save had an error is left in place.
Usage (run inside the repo): dirty-archive.py --archive DIR --keep-path PATH [--keep-path ...] [--apply]   (default: dry run)"""
import argparse, hashlib, re, os, subprocess, sys, tarfile

def git(*a, cwd=None):
    return subprocess.run(["git", *a], capture_output=True, text=True, cwd=cwd)

def status_entries(raw):
    """Split `status --porcelain -z` output into entries; a rename/copy carries its old path as an extra field (kept with it)."""
    parts = raw.split("\0"); out = []; i = 0
    while i < len(parts):
        e = parts[i]; i += 1
        if not e: continue
        if e[0] in "RC" or e[1:2] in ("R", "C"):
            e += " <- " + (parts[i] if i < len(parts) else ""); i += 1
        out.append(e)
    return out

def uid(path):
    """Unique per worktree: folder name plus 8 hex of sha1 of the full resolved path."""
    rp = os.path.realpath(path)
    return re.sub(r"[^A-Za-z0-9._-]", "_", os.path.basename(rp)) + "-" + hashlib.sha1(rp.encode()).hexdigest()[:8]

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
    st = status_entries(git("-C", w["path"], "status", "--porcelain", "-z", "--untracked-files=normal").stdout)
    if st: todo.append((w, st))
print(f"dirty worktrees: {len(todo)}")
for w, st in todo: print("  %-28s %2d changes" % (os.path.basename(w["path"]), len(st)))
if not a.apply: print("dry run"); sys.exit(0)
os.makedirs(d, exist_ok=True, mode=0o700); os.chmod(a.archive, 0o700); os.chmod(d, 0o700)
os.umask(0o077)
refs = []; ok = []; fail = []
seen = set()
for w, st in todo:
    n = uid(w["path"]); p = w["path"]; r = "refs/archive/dirty/" + n
    names = [os.path.join(d, n + s_) for s_ in (".patch", "-untracked.tar.gz", ".status.txt")]
    clash = [x for x in names if os.path.lexists(x)] + ([r] if r in seen or git("show-ref", "--verify", "--quiet", r).returncode == 0 else [])
    if n in seen or clash: fail.append((n, "target already exists, left in place: %s" % ", ".join(clash or [n]))); continue
    seen.add(n); seen.add(r)
    dr = git("-C", p, "diff", "HEAD", "--binary")
    if dr.returncode != 0: fail.append((n, "diff failed")); continue
    open(names[0], "w").write(dr.stdout)
    un = [e[3:] for e in st if e.startswith("??")]
    bad = False
    with tarfile.open(names[1], "w:gz") as t:
        for f in un:
            try: t.add(os.path.join(p, f), arcname=f)
            except Exception as e: bad = True; fail.append((n, "untracked file not saved: %s" % f))
    if bad: continue
    open(names[2], "w").write("head %s\n%s\n" % (w["head"], "\n".join(st)))
    git("update-ref", r, w["head"]); refs.append(r); ok.append(w)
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
sys.exit(1 if fail else 0)
