#!/usr/bin/env python3
"""39.odsp.proof.py -- :test_tool: for plan 39 C.1 (10-box ODSP proof of fleet-top).

Driver = this process (run on c01).  Targets over ssh.  One viewer:

    bin/fleet-top.py --stream -b <BOXES> --remote-env ORCH_STATE_GLOBS=<real>:<scratch>

runs for DURATION seconds while real sessions run.  Measured:

  latency   change -> viewer.  Per box, a persistent control ssh (set up once,
            so no ssh handshake in the number) toggles a fake live lock in a
            scratch session dir APPENDED to the real globs -- the real
            session-state is never written: `exec -a copilot-fake-39c sleep`
            + inuse.<pid>.lock (expect BUSY/live), then `kill` (expect DEAD).
            t0 = driver clock when the command is written to the control
            shell; t1 = driver clock when the viewer's stream line shows the
            state.  So each sample is an UPPER bound, driver clock only (no
            cross-box clock skew).
  viewer    utime+stime of fleet-top.py (and of its ssh children) / wall.
  watcher   per box, utime+stime of the remote `python3 -u - --watch` / its
            etime, read over a fresh ssh before the viewer exits.  Worst box.
  flips     (1) probe flips: every probe transition must arrive (0 timeouts).
            (2) real sessions: the viewer's FINAL wsl state per box is
            compared with `recipes.sh ghcp` run right after (w* entries only;
            c* = container sessions, which the collector's globs do not read).

GREEN = median latency < 2s, worst watcher < 1% core, 0 missed flips.
Usage: 39.odsp.proof.py [DURATION_S=600] [BOXES=c00,..,c08,c17]
"""
import json, os, re, statistics, subprocess, sys, threading, time

os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", ".."))
DUR = int(sys.argv[1]) if len(sys.argv) > 1 else 600
BOXES = (sys.argv[2] if len(sys.argv) > 2 else "c00,c01,c02,c03,c04,c05,c06,c07,c08,c17").split(",")
U = "00000000-0000-4000-8000-00000039c001"
S = "/tmp/39odsp"
SG = "/root/.copilot/session-state:/home/*/.copilot/session-state:" + S
PERIOD = 60          # one BUSY->DEAD probe cycle per box per minute, staggered
AWAIT = 10.0         # a probe not seen in 10s counts as MISSED (and is logged)
TICKS = os.sysconf("SC_CLK_TCK")

def log(*a):
    print(time.strftime("%H:%M:%S"), *a, flush=True)

# ---- viewer ----------------------------------------------------------------
viewer = subprocess.Popen(["python3", "bin/fleet-top.py", "--stream", "-b", ",".join(BOXES),
                           "--remote-env", "ORCH_STATE_GLOBS=" + SG],
                          stdout=subprocess.PIPE, stderr=open("/tmp/39odsp.viewer.err", "w"),
                          text=True, bufsize=1)
cond = threading.Condition()
latest = {}          # box -> doc
nlines = [0]
states = {}          # (box, uuid) -> [state,...] transitions seen (real sessions)

def reader():
    for line in viewer.stdout:
        m = json.loads(line)
        with cond:
            nlines[0] += 1
            for b, d in m["boxes"].items():
                latest[b] = d
                for s in d.get("sessions") or []:
                    k = (b, s["uuid"])
                    h = states.setdefault(k, [])
                    if not h or h[-1] != s["state"]:
                        h.append(s["state"])
            cond.notify_all()
threading.Thread(target=reader, daemon=True).start()

def fake(b):
    d = latest.get(b) or {}
    for s in d.get("sessions") or []:
        if s["uuid"] == U:
            return s
    return None

def await_state(b, pred, t0):
    with cond:
        while True:
            s = fake(b)
            if s and pred(s):
                return time.monotonic() - t0
            left = AWAIT - (time.monotonic() - t0)
            if left <= 0:
                return None
            cond.wait(left)

# ---- control shells --------------------------------------------------------
SETUP = f"""S={S}; D=$S/{U}; rm -rf "$S"; mkdir -p "$D"; echo "name: fake-39odsp" > "$D/workspace.yaml"
now=$(date -u +%FT%T.000Z)
printf '{{"type":"session.start","timestamp":"%s","data":{{"startTime":"%s","selectedModel":"fake","context":{{"cwd":"/tmp"}}}}}}\\n{{"type":"user.message","timestamp":"%s","data":{{}}}}\\n' "$now" "$now" "$now" > "$D/events.jsonl"
FP=; echo READY
"""
ctl = {}
for b in BOXES:
    p = subprocess.Popen(["ssh", "-o", "BatchMode=yes", "-T", b + "wsl", "bash"],
                         stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                         text=True, bufsize=1)
    p.stdin.write(SETUP); p.stdin.flush()
    ctl[b] = p
for b, p in ctl.items():
    l = ""
    while "READY" not in l:
        l = p.stdout.readline()
        if not l:
            log(f"FAIL {b} control shell died"); sys.exit(1)

# wait for the first full map (every box has a doc or is down)
with cond:
    while len(latest) < len(BOXES) or any("connecting" == d.get("down") for d in latest.values()):
        cond.wait()
log("viewer map complete:", {b: ("down:" + d["down"]) if "down" in d else len(d["sessions"]) for b, d in latest.items()})

lat = {b: [] for b in BOXES}
missed = []
def prober(b, offset):
    time.sleep(offset)
    end = T_START + DUR - 5
    while time.monotonic() < end:
        c0 = time.monotonic()
        p = ctl[b]
        t0 = time.monotonic()
        p.stdin.write(f'bash -c "exec -a copilot-fake-39c sleep 900" & FP=$!; touch "$D/inuse.$FP.lock"\n'); p.stdin.flush()
        dt = await_state(b, lambda s: s["live"] and s["state"] == "BUSY", t0)
        (lat[b].append(("BUSY", dt)) if dt is not None else missed.append((b, "BUSY", time.strftime("%T"))))
        time.sleep(max(0, PERIOD / 2 - (time.monotonic() - c0)))
        t0 = time.monotonic()
        p.stdin.write('kill $FP; wait $FP 2>/dev/null\n'); p.stdin.flush()
        dt = await_state(b, lambda s: s["state"] == "DEAD", t0)
        (lat[b].append(("DEAD", dt)) if dt is not None else missed.append((b, "DEAD", time.strftime("%T"))))
        p.stdin.write('rm -f "$D"/inuse.*.lock\n'); p.stdin.flush()
        time.sleep(max(0, PERIOD - (time.monotonic() - c0)))

def cpu(pid):
    f = open(f"/proc/{pid}/stat").read().rsplit(")", 1)[1].split()
    return (int(f[11]) + int(f[12])) / TICKS

def children(pid):
    out = subprocess.run(["ps", "-o", "pid=", "--ppid", str(pid)], capture_output=True, text=True).stdout
    return [int(x) for x in out.split()]

T_START = time.monotonic()
v_cpu0 = cpu(viewer.pid); ssh_cpu0 = sum(cpu(c) for c in children(viewer.pid))
ths = [threading.Thread(target=prober, args=(b, i * PERIOD / len(BOXES)), daemon=True) for i, b in enumerate(BOXES)]
for t in ths: t.start()
for t in ths: t.join()
wall = time.monotonic() - T_START
v_cpu = cpu(viewer.pid) - v_cpu0; ssh_cpu = sum(cpu(c) for c in children(viewer.pid)) - ssh_cpu0

# ---- watcher CPU per box (while the viewer is still attached) ---------------
W_CMD = r"""for p in $(pgrep -f 'python3 -u - --watch'); do
  grep -qs 39odsp /proc/$p/environ || continue
  s=$(cut -d')' -f2 /proc/$p/stat); set -- $s; t=$(( ${12} + ${13} )); e=$(ps -o etimes= -p $p)
  echo "$p $t $(getconf CLK_TCK) $e"; done"""
watch = {}
def wcpu(b):
    r = subprocess.run(["ssh", "-o", "BatchMode=yes", b + "wsl", W_CMD], capture_output=True, text=True, timeout=60)
    rows = [l.split() for l in r.stdout.splitlines() if l.strip()]
    watch[b] = [(int(t) / int(hz), int(e)) for _, t, hz, e in rows]
wt = [threading.Thread(target=wcpu, args=(b,)) for b in BOXES]
for t in wt: t.start()
for t in wt: t.join()

with cond:
    final = {b: {s["uuid"]: (s.get("name"), s["state"]) for s in (d.get("sessions") or []) if s["uuid"] != U}
             for b, d in latest.items()}
    snaps = nlines[0]
viewer.terminate(); viewer.wait()
for b, p in ctl.items():
    p.stdin.write('kill $FP 2>/dev/null; rm -rf "$S"; exit\n'); p.stdin.flush(); p.wait()

# ---- real-session cross-check vs recipes.sh ghcp ----------------------------
g = subprocess.run([".github/skills/fleet_ssh/recipes.sh", "ghcp"], capture_output=True, text=True).stdout
ghcp = {}
for line in g.splitlines():
    f = re.split(r"\s{2,}", line.strip())
    if not f or f[0] not in BOXES or len(f) < 5:
        continue
    st = {}
    for part in f[4].split(" | "):
        m = re.match(r"(w\d+):([A-Z]+)", part.strip())
        if m:
            st[m.group(1)] = m.group(2)
    ghcp[f[0]] = sorted(st.values())

# ---- report ----------------------------------------------------------------
print()
allv = [dt for b in BOXES for _, dt in lat[b]]
print(f"DURATION {wall:.0f}s  boxes={len(BOXES)}  stream lines={snaps}  probe samples={len(allv)}  missed={len(missed)}")
print(f"{'box':5} {'n':>3} {'median':>7} {'p90':>6} {'max':>6}   watcher cpu (s / etime s = %core)")
worst = 0.0
for b in BOXES:
    v = sorted(dt for _, dt in lat[b])
    w = watch.get(b) or []
    ws = "  ".join(f"{c:.2f}/{e}={100 * c / max(e, 1):.2f}%" for c, e in w) or "NONE FOUND"
    for c, e in w:
        worst = max(worst, 100 * c / max(e, 1))
    if v:
        print(f"{b:5} {len(v):>3} {statistics.median(v):7.3f} {v[int(.9 * (len(v) - 1))]:6.3f} {v[-1]:6.3f}   {ws}")
    else:
        print(f"{b:5}   0       -      -      -   {ws}")
med = statistics.median(allv) if allv else 99
print(f"ALL   {len(allv):>3} {med:7.3f} {sorted(allv)[int(.9 * (len(allv) - 1))] if allv else 0:6.3f} {max(allv) if allv else 0:6.3f}")
print(f"viewer cpu {v_cpu:.2f}s / {wall:.0f}s = {100 * v_cpu / wall:.2f}% core;  its {len(BOXES)} ssh clients {ssh_cpu:.2f}s = {100 * ssh_cpu / wall:.2f}%")
print(f"worst watcher {worst:.2f}% core")
for m in missed:
    print("MISSED probe", *m)
mism = 0
for b in BOXES:
    mine = sorted(st for _, st in final.get(b, {}).values())
    theirs = ghcp.get(b)
    tag = "same" if mine == theirs else "DIFF"
    mism += tag == "DIFF"
    print(f"flips {b}: viewer {mine}  ghcp {theirs}  {tag}")
trans = {k: h for k, h in states.items() if k[1] != U and len(h) > 1}
print(f"real-session transitions seen on the viewer: {len(trans)} sessions")
for (b, u), h in sorted(trans.items()):
    print(f"   {b} {u[:8]} {'->'.join(h)}")
green = med < 2 and worst < 1 and not missed and mism == 0
print("GREEN" if green else "RED", f"(median {med:.3f}s<2, watcher {worst:.2f}%<1, missed {len(missed)}=0, ghcp diffs {mism}=0)")
sys.exit(0 if green else 1)
