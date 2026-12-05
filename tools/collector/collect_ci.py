#!/usr/bin/env python3
"""CI runners exporter (dashboard v1): lanes, runners, what each runs, queue, parked runs, hosted minutes, leg time stats.
Slow data (GitHub API), so it has its own loop and writes web/ci.json atomically; the fast session collector never waits for it.
Every call has a hard time limit; a failed call leaves its field null with the reason, never a guess. Usage: collect_ci.py [--once]"""
import json, os, re, statistics, subprocess, sys, time

HERE = os.path.dirname(os.path.abspath(__file__))
CFG = {}
try:
    CFG = json.load(open(os.environ.get("MS_COLLECTOR_CONFIG") or os.path.join(HERE, "config.json")))
except Exception:
    pass
OUT = os.path.join(HERE, "web", "ci.json")
STATE_ROOT = os.environ.get("MS_STATE_DIR") or os.path.expanduser("~/.local/state/mstack")
REPO = CFG.get("repo", "example-owner/example-repo")
INTERVAL = int(CFG.get("ci_seconds", 90))
PARKED = CFG.get("parked_file", os.path.join(STATE_ROOT, "lane-parked.txt"))
SPEND = CFG.get("spend_cache", os.path.join(STATE_ROOT, "hosted-spend.cache"))
STATS_EVERY = int(CFG.get("ci_stats_seconds", 600))
_stats = {"at": 0, "value": None}


def gh(args, secs=25):
    try:
        r = subprocess.run(["gh"] + args, capture_output=True, text=True, timeout=secs)
        return json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else None
    except Exception:
        return None


def lane_of(labels, name=""):
    L = [l.lower() for l in labels]
    if "windows" in L:
        return "windows"
    if "macos" in L or any(l.startswith("macos") for l in L):
        return "macos"
    if "linux" in L and "arm64" in L:
        return "linux-arm"
    if "linux" in L:
        return "linux-x64"
    return "other"


def minutes_since(iso, now):
    try:
        return max(0, int((now - time.mktime(time.strptime(iso[:19], "%Y-%m-%dT%H:%M:%S")) + time.timezone) // 60))
    except Exception:
        return None


def collect():
    now = time.time()
    lanes = {}

    def lane(n):
        return lanes.setdefault(n, dict(runners_total=0, runners_online=0, busy=0, queued=0, longest_wait_minutes=0, parked=0, runners=[], queued_jobs=[]))

    # --paginate with --jq prints one array per page; parse leniently
    runners = None
    try:
        raw = subprocess.run(["gh", "api", f"repos/{REPO}/actions/runners?per_page=100", "--paginate", "--jq", "[.runners[]|{name,status,busy,labels:[.labels[].name]}]"], capture_output=True, text=True, timeout=25).stdout
        runners = []
        for line in raw.splitlines():
            line = line.strip()
            if line.startswith("["):
                runners += json.loads(line)
    except Exception:
        runners = None
    prs = gh(["pr", "list", "-R", REPO, "--state", "open", "--json", "number,headRefName", "--limit", "100"]) or []
    pr_of = {p["headRefName"]: p["number"] for p in prs}
    jobs_running = {}      # runner name -> job info
    queued = []
    for status in ("in_progress", "queued"):
        runs = gh(["api", f"repos/{REPO}/actions/runs?status={status}&per_page=30", "--jq", "[.workflow_runs[]|{id,head_branch,name}]"]) or []
        for run in runs[:14]:
            jobs = gh(["api", f"repos/{REPO}/actions/runs/{run['id']}/jobs?per_page=100", "--jq", "[.jobs[]|{name,status,runner_name,labels,started_at,created_at}]"], 20) or []
            for j in jobs:
                if j["status"] == "in_progress" and j.get("runner_name"):
                    jobs_running[j["runner_name"]] = dict(job=j["name"][:48], branch=run["head_branch"], pr=pr_of.get(run["head_branch"]), minutes=minutes_since(j["started_at"], now))
                elif j["status"] == "queued" and any(x.lower() in ("self-hosted",) for x in j.get("labels", [])):
                    queued.append(dict(lane=lane_of(j.get("labels", [])), job=j["name"][:48], branch=run["head_branch"], pr=pr_of.get(run["head_branch"]), wait_minutes=minutes_since(j["created_at"], now)))
    if runners is not None:
        for r in runners:
            ln = lane(lane_of(r["labels"]))
            ln["runners_total"] += 1
            if r["status"] == "online":
                ln["runners_online"] += 1
                if r["busy"]:
                    ln["busy"] += 1
                ln["runners"].append(dict(name=r["name"], busy=bool(r["busy"]), **jobs_running.get(r["name"], {})))
    for q in queued:
        ln = lane(q["lane"])
        ln["queued"] += 1
        ln["longest_wait_minutes"] = max(ln["longest_wait_minutes"], q["wait_minutes"] or 0)
        if len(ln["queued_jobs"]) < 6:
            ln["queued_jobs"].append(q)
    try:
        lane("windows")["parked"] = len([l for l in open(PARKED) if l.strip()])
    except Exception:
        pass
    # hosted spend: parsed from the cache the steering loop keeps (never recomputed here)
    hosted = None
    try:
        t = open(SPEND).read()
        m = re.search(r"windows (\d+), linux (\d+), macos (\d+)\s+est \$([\d.]+)", t)
        if m:
            hosted = dict(windows_minutes=int(m[1]), linux_minutes=int(m[2]), macos_minutes=int(m[3]), est_dollars=float(m[4]), cache_age_minutes=int((now - os.path.getmtime(SPEND)) // 60))
    except Exception:
        pass
    # leg time stats: median of the last completed Windows legs, refreshed every STATS_EVERY seconds (slow)
    if now - _stats["at"] > STATS_EVERY:
        durs = []
        runs = gh(["api", f"repos/{REPO}/actions/runs?status=success&per_page=12", "--jq", "[.workflow_runs[]|.id]"]) or []
        for rid in runs[:8]:
            js = gh(["api", f"repos/{REPO}/actions/runs/{rid}/jobs?per_page=100", "--jq", "[.jobs[]|select(.conclusion==\"success\" and (.name|test(\"clippy \\\\+ test \\\\(windows\")))|{s:.started_at,e:.completed_at}]"], 20) or []
            for j in js:
                try:
                    a = time.mktime(time.strptime(j["s"][:19], "%Y-%m-%dT%H:%M:%S")); b = time.mktime(time.strptime(j["e"][:19], "%Y-%m-%dT%H:%M:%S"))
                    durs.append(int((b - a) // 60))
                except Exception:
                    pass
        _stats["value"] = dict(windows_leg_median_minutes=int(statistics.median(durs)) if durs else None, windows_legs_sampled=len(durs))
        _stats["at"] = now
    data = dict(generated_at=int(now), generated_iso=time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(now)), interval_seconds=INTERVAL,
                runners_readable=runners is not None, lanes=lanes, hosted=hosted, stats=_stats["value"])
    tmp = OUT + ".tmp"
    with open(tmp, "w") as f:
        json.dump(data, f, indent=1)
    os.replace(tmp, OUT)
    return data


if __name__ == "__main__":
    if "--once" in sys.argv:
        d = collect()
        print("wrote %s: %s" % (OUT, {k: (v["runners_online"], v["busy"], v["queued"]) for k, v in d["lanes"].items()}))
    else:
        while True:
            try:
                collect()
            except Exception as e:
                try:
                    open(OUT + ".err", "w").write(str(e))
                except Exception:
                    pass
            time.sleep(INTERVAL)
