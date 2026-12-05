#!/usr/bin/env python3
"""stdin: JSON {"failed": ["test names"...], "has_unnamed_failure": bool}; argv[1]: registry file (lines: test | tracking issue | note).
Prints 'KNOWN <issue1,issue2>' only if EVERY failed test is registered and there is no failure without a test name; else 'UNKNOWN <reason>'."""
import sys, json
reg = {}
for line in open(sys.argv[1]):
    line = line.strip()
    if not line or line.startswith("#"): continue
    n, issue = ([x.strip() for x in line.split("|")] + ["", ""])[:2]; reg[n] = issue
d = json.load(sys.stdin)
if d.get("has_unnamed_failure"): print("UNKNOWN a failed job has no test failure (build, lint, timeout or infrastructure): not auto-handled"); sys.exit(0)
if not d["failed"]: print("UNKNOWN no failed test names found"); sys.exit(0)
miss = [t for t in d["failed"] if t not in reg]
if miss: print("UNKNOWN unregistered failing test: " + ", ".join(miss[:3])); sys.exit(0)
print("KNOWN " + ",".join(sorted({reg[t] for t in d["failed"]})))
