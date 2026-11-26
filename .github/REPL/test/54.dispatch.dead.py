#!/usr/bin/env python3
"""54 H.2 offline test.  Run from the repo root.
candidates() with a fake Watch: a member whose probe says pid= is probed ONCE
per ROOM_DEAD_S (one `-\tdead\tNAME` line), a live member is probed on every
call, and once ROOM_DEAD_S has passed the dead one is probed again."""
import asyncio, contextlib, importlib.util, io, os, shutil, subprocess, sys, tempfile
sys.path.insert(0, "bin")
spec = importlib.util.spec_from_file_location("rd", "bin/room-dispatch.py")
rd = importlib.util.module_from_spec(spec)
argv, sys.argv = sys.argv, ["x"]
spec.loader.exec_module(rd)
sys.argv = argv
fails = 0


def check(ok, what):
    global fails
    fails += not ok
    print("PASS" if ok else "FAIL", what)


probes: dict[str, int] = {}


class FakeWatch:
    def __init__(self, host, name, sid, mode):
        self.name = name
    async def start(self):
        probes[self.name] = probes.get(self.name, 0) + 1
        return {"sid": "S" + self.name, "pid": "" if self.name.startswith("dead") else "42",
                "idle": "1", "hitl": "0"}


rd.Watch = FakeWatch
clock = [1000.0]
rd.time.monotonic = lambda: clock[0]
d = object.__new__(rd.Dispatcher)
d.st = {"T": {"state": "open", "task": {"from": "human", "repo": "cluster@master",
                                        "needs": {"tier": "wsl"}, "to": "any"}}}
d.lines, d.reg_rows, d.busy, d.lockskip, d.dead = [], [], set(), {}, {}
d.island, d.home = {"c00": "main"}, "main"
mem = {n: {"box": "c00", "tier": "wsl", "repos": ["cluster"]} for n in ("dead1", "dead2", "live1")}
d.joined = lambda: mem
d.locked_elsewhere = lambda n: False
async def sj(host): return {}
async def load(host, rows): return 0, 0
d.sessions_json, d.load = sj, load


def cand():
    buf = io.StringIO()
    with contextlib.redirect_stdout(buf):
        c = asyncio.run(d.candidates("T"))
    return [k for x in c for k in mem if x.get("sid") == "S" + k], buf.getvalue()

os.environ["ROOM_DEAD_S"] = "600"
c1, o1 = cand()
check(probes == {"dead1": 1, "dead2": 1, "live1": 1}, f"call 1 probes everyone once {probes}")
check(o1.count("\tdead\t") == 2 and "-\tdead\tdead1" in o1, "call 1: one dead line per dead member")
check(c1 == ["live1"], f"call 1 candidate = live1 {c1}")
for _ in range(5):
    clock[0] += 100                   # 500 s later, still < ROOM_DEAD_S
    c, o = cand()
check(probes == {"dead1": 1, "dead2": 1, "live1": 6}, f"within ROOM_DEAD_S: dead not re-probed, live every call {probes}")
check("dead" not in o.replace("live1", ""), "within ROOM_DEAD_S: no dead/candidate line for dead members")
clock[0] += 101                       # 601 s after the first probe
c, o = cand()
check(probes == {"dead1": 2, "dead2": 2, "live1": 7}, f"after ROOM_DEAD_S: dead probed once more {probes}")
check(o.count("\tdead\t") == 2, "after ROOM_DEAD_S: dead line again")

# ---- WATCH_PY wake: the dir it made is replaced by the CLI ----------------
home = tempfile.mkdtemp()
sid = "00000000-0000-0000-0000-000000000054"
H = f"{home}/.copilot/session-state"
os.makedirs(H)
w = subprocess.Popen([sys.executable, "-c", rd.WATCH_PY, "n", sid, "wake"], stdout=subprocess.PIPE,
                     stderr=subprocess.PIPE, text=True, env={**os.environ, "HOME": home})
while not os.path.isdir(f"{H}/{sid}"):         # it made the dir and is about to watch it
    pass
subprocess.run(["sleep", "0.5"])               # let its inotifywait establish
tmp = f"{H}/.tmp-{sid}"
os.makedirs(tmp)
open(f"{tmp}/events.jsonl", "w").write('{"type": "session.start", "data": {}}\n')
held = os.open(f"{H}/{sid}", os.O_RDONLY)      # someone still holds the old dir (cj01):
os.rename(tmp, f"{H}/{sid}")                   # rename OVER it -> the old inode gets IN_ATTRIB
                                               # only, no DELETE_SELF/IGNORED while held
import selectors                               # wake mode never exits: read its UP line only
sel = selectors.DefaultSelector(); sel.register(w.stdout, selectors.EVENT_READ)
out = w.stdout.readline() if sel.select(10) else "TIMEOUT"
w.kill(); os.close(held)
check(out.startswith(f"UP sid={sid}"), f"WATCH_PY wake survives a replaced sid dir ({out.strip()[:40]!r})")
shutil.rmtree(home)

# ---- WATCH_PY wake: the swap delivers NO event at all (cj01 04:38Z) -------
home = tempfile.mkdtemp(); H = f"{home}/.copilot/session-state"; os.makedirs(H)
fb = f"{home}/bin"; os.makedirs(fb)            # an inotifywait that never reports
open(f"{fb}/inotifywait", "w").write("#!/bin/sh\necho 'Watches established.' >&2\nexec sleep 600\n")
os.chmod(f"{fb}/inotifywait", 0o755)
w = subprocess.Popen([sys.executable, "-c", rd.WATCH_PY, "n", sid, "wake"], stdout=subprocess.PIPE,
                     stderr=subprocess.PIPE, text=True,
                     env={**os.environ, "HOME": home, "PATH": f"{fb}:{os.environ['PATH']}"})
subprocess.run(["sleep", "0.5"])
open(f"{H}/{sid}/events.jsonl", "w").write('{"type": "session.start", "data": {}}\n')
sel = selectors.DefaultSelector(); sel.register(w.stdout, selectors.EVENT_READ)
out = w.stdout.readline() if sel.select(10) else "TIMEOUT"
w.kill()
check(out.startswith(f"UP sid={sid}"), f"WATCH_PY wake re-checks with no inotify event ({out.strip()[:40]!r})")
shutil.rmtree(home)
print("ALL PASS" if not fails else f"{fails} FAIL")
sys.exit(1 if fails else 0)
