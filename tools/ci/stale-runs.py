#!/usr/bin/env python3
"""Decide which CI runs are provably useless. Input (stdin JSON): {"now": epoch, "tip": sha, "phase": branch,
 "prs": [{"branch":..., "head":..., "state":"OPEN|CLOSED|MERGED"}], "runs": [{"id":..,"event":..,"branch":..,"sha":..,"created":epoch,"status":..}]}
Output: one run id per line to cancel. Rules: never a run younger than 180 s; a push run on the integration branch whose sha != tip;
a pull_request run whose PR is not OPEN, or whose head sha != the PR's current head. Everything else is kept (an unknown PR is KEPT, never cancelled on a guess)."""
import sys, json
d = json.load(sys.stdin); prs = {p["branch"]: p for p in d["prs"]}
for r in d["runs"]:
    if r["status"] not in ("queued", "in_progress"): continue
    if d["now"] - r["created"] < 180: continue
    if r["event"] == "push" and r["branch"] == d["phase"] and r["sha"] != d["tip"]:
        print(r["id"]); continue
    if r["event"] == "pull_request":
        p = prs.get(r["branch"])
        if p is not None and (p["state"] != "OPEN" or p["head"] != r["sha"]):
            print(r["id"])
