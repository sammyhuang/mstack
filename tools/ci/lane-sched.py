#!/usr/bin/env python3
"""Scarce-lane scheduler decision. stdin JSON: {"cap": 2, "prio": ["branch",...], "jobs": [{"run":id,"branch":b,"status":"queued|in_progress","other_active":bool}], "parked": [{"run":id,"branch":b}]}
Output lines: 'CANCEL <run> <branch>' (park) and 'UNPARK <run> <branch>'. Rules: never touch a running job; only (slots_free + 1) jobs may wait in the CI queue,
chosen by priority; a waiting job is parked (its run cancelled) only if NO other job of that run is still active (we would lose other legs); parked runs return in priority order when room appears."""
import sys, json
d = json.load(sys.stdin); prio = d["prio"]; rank = lambda b: prio.index(b) if b in prio else len(prio)
running = [j for j in d["jobs"] if j["status"] == "in_progress"]
waiting = sorted([j for j in d["jobs"] if j["status"] == "queued"], key=lambda j: (rank(j["branch"]), j["run"]))
allowed = max(0, d["cap"] - len(running)) + 1
keep = waiting[:allowed]
for j in waiting[allowed:]:
    if not j["other_active"]: print(f"CANCEL {j['run']} {j['branch']}")
room = allowed - len(keep)
for p in sorted(d.get("parked", []), key=lambda p: (rank(p["branch"]), p["run"]))[:max(0, room)]:
    print(f"UNPARK {p['run']} {p['branch']}")
