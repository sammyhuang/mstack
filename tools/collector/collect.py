#!/usr/bin/env python3
"""Fleet status exporter (MVP v0). Reads the roster and the steering state files, writes web/status.json atomically.
Never blocks: every external call has a hard time limit; anything unreadable becomes null with a reason, never a guess.
Usage: collect.py [--once]  (loops every INTERVAL seconds unless --once)"""
import json, os, re, shlex, subprocess, sys, time

HERE = os.path.dirname(os.path.abspath(__file__))
CFG_PATH = os.environ.get("MS_COLLECTOR_CONFIG") or os.path.join(HERE, "config.json")
CFG = json.load(open(CFG_PATH)) if os.path.exists(CFG_PATH) else {}
LOCAL_HOST = CFG.get("local_host", "host-a")       # the host this collector runs on; every other host is reached through "remote"
STATE_ROOT = os.environ.get("MS_STATE_DIR") or os.path.expanduser("~/.local/state/mstack")
ROSTER = os.path.join(HERE, CFG.get("roster", os.path.join(STATE_ROOT, "roster.txt")))   # absolute paths are kept as they are
OUT = os.path.join(HERE, "web", "status.json")
INTERVAL = int(CFG.get("collect_seconds", 20))
STATE = CFG.get("state_dir", STATE_ROOT)            # idlesince.*, bg.*, heartbeat, lock.feeder/pid
QUEUES = CFG.get("queue_dir", os.path.join(STATE_ROOT, "queues"))    # <name>.q, <name>.last
REVIEW = os.path.expanduser(CFG.get("review_dir", "~/reviews"))
REVIEW_DIRS = CFG.get("review_dirs", {})            # {"reviewer-name": "queue-dir-under-review_dir"}
REMOTE = CFG.get("remote", {})                     # {"host-b": "ssh -o BatchMode=yes -i ~/.ssh/KEY user@host-b"}: how to reach a host other than this one
# PATH prefix for remote shells (tmux often lives outside a non-interactive ssh PATH): env MS_REMOTE_PATH, then config.json "remote_path"
REMOTE_PATH = os.environ.get("MS_REMOTE_PATH") or CFG.get("remote_path") or "/usr/local/bin:/opt/homebrew/bin"
SAFE_NAME = re.compile(r"^[A-Za-z0-9._-]+$")       # session names go into remote shell commands: nothing else is accepted
STALL_MIN = int(CFG.get("stall_minutes", 12))
LOAD_WARN = float(CFG.get("load_warn", 14))

BUSY = re.compile(r"[0-9]+ agents? running|esc to interrupt|queued messages|[0-9]+(m|s)( [0-9]+s)? · [↑↓]|Running…|Working…|Agent Running|[⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏]|[✻✶✳✽✢·] [A-Za-z]+…")
SPIN = re.compile(r"\((?:(\d+)h )?(?:(\d+)m )?(\d+)s")
MODEL = [re.compile(p, re.I) for p in (r"(?:Sonnet|Opus|Fable|Haiku)[ -]?\d(?:[.-]\d)?", r"DeepSeek V[\d.]+ \w+", r"K\d(?:\.\d)? (?:Preview|Pro|Flash)")]


def run(cmd, secs, shell=False):
    try:
        r = subprocess.run(cmd, shell=shell, capture_output=True, text=True, timeout=secs)
        return r.stdout
    except Exception:
        return None


def roster():
    rows = []
    for line in open(ROSTER):
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        p = line.split("|", 3)
        if len(p) == 4:
            rows.append(dict(name=p[0], host=p[1], kind=p[2], role=p[3]))
    return rows


def panes(rows):
    """name -> pane text (last lines) or None. One local tmux call per session, one ssh per remote host."""
    out = {}
    for r in rows:
        if r["host"] == LOCAL_HOST:
            t = run(["tmux", "capture-pane", "-p", "-t", r["name"]], 5)
            out[r["name"]] = "\n".join(t.splitlines()[-16:]) if t else None
    for host, ssh in REMOTE.items():
        names = [r["name"] for r in rows if r["host"] == host and SAFE_NAME.match(r["name"])]
        if not names:
            continue
        script = "export PATH=%s:$PATH; for s in %s; do echo @@$s; tmux capture-pane -p -t $s 2>/dev/null | tail -16; done; echo @@LOAD; uptime; echo @@SWAP; sysctl vm.swapusage" % (REMOTE_PATH, " ".join(names))
        t = run(ssh + " " + shlex.quote(script), 25, shell=True)
        cur = None
        for n in names:
            out[n] = None
        if t:
            buf = {}
            for line in t.splitlines():
                if line.startswith("@@"):
                    cur = line[2:]
                    buf[cur] = []
                elif cur is not None:
                    buf[cur].append(line)
            for n in names:
                if n in buf and any(l.strip() for l in buf[n]):
                    out[n] = "\n".join(buf[n])
            out["__load_" + host] = " ".join(buf.get("LOAD", []))
            out["__swap_" + host] = " ".join(buf.get("SWAP", []))
    return out


def readint(path):
    try:
        return int(open(path).read().strip())
    except Exception:
        return None


def mins(epoch, now):
    return None if epoch is None else max(0, int((now - epoch) // 60))


def session(r, pane, now):
    n = r["name"]
    s = dict(r)
    s["model"] = None
    s["model_source"] = None
    s["state"] = "unknown"
    s["state_minutes"] = None
    s["detail"] = "pane not readable" if pane is None else ""
    if pane:
        tail = "\n".join(pane.splitlines()[-14:])
        for rx in MODEL:
            m = rx.search(pane)
            if m:
                s["model"] = m.group(0)
                s["model_source"] = "pane"
                break
        busy = any(BUSY.search(l) for l in tail.splitlines() if "· done " not in l)
        s["state"] = "working" if busy else "idle"
        body = [l.strip() for l in tail.splitlines() if l.strip() and not l.strip().startswith(("─", "╭", "╰", "│", "⏵", "❯"))]
        skip = re.compile(r"Update (available|installed)|bypass permissions|· done |^[◯⏺] |\?\s*for shortcuts|How is Claude|ctrl\+|Queued|esc to interrupt|shift\+tab")
        body = [l for l in body if not skip.search(l)]
        s["detail"] = (body[-1] if body else "")[:120] if CFG.get("show_detail", False) else ""   # screen text can hold private data: off unless asked for
        if not busy and re.search(r"How is Claude doing this session|1: Bad", tail):
            s["state"] = "idle"; s["detail"] = "waiting on the rating question (press 0)"
        if busy:
            sp = [m for m in SPIN.finditer(tail)]
            if sp:
                h, mi, se = sp[-1].groups()
                s["state_minutes"] = int(h or 0) * 60 + int(mi or 0)
        else:
            s["state_minutes"] = mins(readint(f"{STATE}/idlesince.{n}"), now)
    if s["model"] is None and n in CFG.get("model_hints", {}):
        s["model"] = CFG["model_hints"][n]          # the pane does not show it: a hint from config, marked as such
        s["model_source"] = "hint"
    s["background_tasks"] = readint(f"{STATE}/bg.{n}")
    q = f"{QUEUES}/{n}.q"
    if os.path.exists(q):
        lines = [l.rstrip("\n") for l in open(q) if l.strip()]
        s["queue_depth"] = len(lines)
        s["queue_head"] = lines[0][: int(CFG.get("head_chars", 110))] if (lines and CFG.get("show_queue_head", False)) else ""   # queue text can hold private data: off unless asked for
        s["last_dispatch_minutes"] = mins(readint(f"{QUEUES}/{n}.last"), now)
    elif r["kind"] == "reviewer" and n in REVIEW_DIRS:
        d = os.path.join(REVIEW, REVIEW_DIRS[n])
        files = sorted(f for f in os.listdir(d) if f.endswith(".md")) if os.path.isdir(d) else []
        s["queue_depth"] = len(files)
        s["queue_head"] = files[0] if files else ""
        s["last_dispatch_minutes"] = None
    else:
        s["queue_depth"] = None
        s["queue_head"] = ""
        s["last_dispatch_minutes"] = None
    return s


def hosts(pane_map, now):
    h = {}
    try:
        h[LOCAL_HOST] = dict(load=[round(x, 1) for x in os.getloadavg()])
    except Exception:
        h[LOCAL_HOST] = dict(load=None)
    def swap(txt):
        m = re.search(r"total = ([\d.]+)M\s+used = ([\d.]+)M", txt or "")
        return round(100 * float(m[2]) / float(m[1])) if m and float(m[1]) else None
    h[LOCAL_HOST]["swap_percent"] = swap(run("sysctl vm.swapusage", 5, shell=True))
    for k, v in pane_map.items():
        if k.startswith("__swap_") and k[7:] in h:
            h[k[7:]]["swap_percent"] = swap(v)
        if k.startswith("__load_"):
            m = re.search(r"load averages?: ([\d.]+)[, ]+([\d.]+)[, ]+([\d.]+)", v or "")
            h[k[7:]] = dict(load=[float(x) for x in m.groups()] if m else None)
    return h


def alerts(sessions, hosts_, now):
    a = []
    hb = None
    try:
        hb = int(now - os.path.getmtime(f"{STATE}/heartbeat"))
    except Exception:
        pass
    if hb is None or hb > 300:
        a.append(dict(level="red", text="steering watcher heartbeat is %s" % ("missing" if hb is None else "%d s old" % hb)))
    fp = readint(f"{STATE}/lock.feeder/pid"); alive = False        # the feeder is its own process with a pid file: check exactly that pid
    if fp:
        try:
            os.kill(fp, 0); alive = True
        except OSError:
            alive = False
    miss = os.path.join(STATE, ".feeder_miss")
    if not alive:
        n = (readint(miss) or 0) + 1
        try: open(miss, "w").write(str(n))
        except OSError: pass
        if n >= 2:      # one miss may be a restart; two in a row is real
            a.append(dict(level="red", text="feeder (dispatch loop) is not running"))
    elif os.path.exists(miss):
        os.remove(miss)
    for s in sessions:
        if s["state"] == "unknown" and s["kind"] != "steerer":
            a.append(dict(level="amber", text="%s: pane not readable (session missing or host unreachable)" % s["name"]))
        if s["kind"] == "builder" and s["state"] == "idle" and (s["queue_depth"] or 0) > 0 and (s["state_minutes"] or 0) >= STALL_MIN and (s["last_dispatch_minutes"] or 0) >= STALL_MIN:
            a.append(dict(level="red", text="%s idle %d min with %d queued and no dispatch for %d min (feeder stalled?)" % (s["name"], s["state_minutes"], s["queue_depth"], s["last_dispatch_minutes"])))
    for name, v in hosts_.items():
        if v.get("load") and v["load"][0] > LOAD_WARN:
            a.append(dict(level="amber", text="%s load %.1f" % (name, v["load"][0])))
    return a


def reload_cfg():
    """config.json is re-read every cycle: thresholds, model hints and the page settings change without a restart"""
    global CFG, STALL_MIN, LOAD_WARN, INTERVAL
    try:
        CFG = json.load(open(os.path.join(HERE, "config.json")))
    except Exception:
        pass
    STALL_MIN = int(CFG.get("stall_minutes", 12))
    LOAD_WARN = float(CFG.get("load_warn", 14))
    INTERVAL = int(CFG.get("collect_seconds", 20))


def collect():
    reload_cfg()
    now = time.time()
    rows = roster()
    pm = panes(rows)
    ss = []
    for r in rows:
        if r["kind"] == "steerer":      # the steerer is this process's own session: shown, not classified
            hint = CFG.get("model_hints", {}).get(r["name"])
            s = dict(r, model=hint, model_source="hint" if hint else None, state="steering", state_minutes=None, detail="", background_tasks=None, queue_depth=None, queue_head="", last_dispatch_minutes=None)
            ss.append(s)
            continue
        ss.append(session(r, pm.get(r["name"]), now))
    h = hosts(pm, now)
    data = dict(generated_at=int(now), generated_iso=time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(now)), interval_seconds=INTERVAL,
                sessions=ss, hosts=h, alerts=alerts(ss, h, now), roster_file=os.path.basename(ROSTER), ui=CFG.get("web", {}))
    tmp = OUT + ".tmp"
    with open(tmp, "w") as f:
        json.dump(data, f, indent=1)
    os.replace(tmp, OUT)
    return data


if __name__ == "__main__":
    if "--once" in sys.argv:
        d = collect()
        print("wrote %s (%d sessions, %d alerts)" % (OUT, len(d["sessions"]), len(d["alerts"])))
    else:
        while True:
            try:
                collect()
            except Exception as e:     # never die: write the error so the page can show it
                try:
                    open(OUT + ".err", "w").write(str(e))
                except Exception:
                    pass
            time.sleep(INTERVAL)
