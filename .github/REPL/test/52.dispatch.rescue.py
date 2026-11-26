#!/usr/bin/env python3
"""52 C offline test.  Run from the repo root.
C.1: WATCH_PY (hold mode) says ERR for a session whose last event is
     session.error, clears on a later turn, and says ERR again on a new one.
C.2: hold() given a Watch that emits ERR calls rescue() exactly once;
     RESCUED keeps holding, FAILED reclaims (a strike)."""
import asyncio, importlib.util, json, os, subprocess, sys, tempfile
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


# ---- C.1: the real WATCH_PY against a fixture session ----------------------
home = tempfile.mkdtemp()
sid = "00000000-0000-0000-0000-000000000052"
d = f"{home}/.copilot/session-state/{sid}"
os.makedirs(d)
cli = subprocess.Popen(["bash", "-c", "exec -a copilot sleep 600"])
open(f"{d}/inuse.{cli.pid}.lock", "w").close()
f = f"{d}/events.jsonl"
def ev(t, **x):
    with open(f, "a") as h:
        h.write(json.dumps({"type": t, "data": x}) + "\n")
ev("user.message", content="work"); ev("session.error", message="No response was returned")
w = subprocess.Popen([sys.executable, "-c", rd.WATCH_PY, "n", sid, "hold"], stdout=subprocess.PIPE,
                     text=True, env={**os.environ, "HOME": home})
def line():
    return w.stdout.readline().split()[0]
check(line() == "UP" and line() == "ERR", "C.1 ERR at attach (last event session.error)")
ev("assistant.turn_start"); ev("assistant.message", content="ok", toolRequests=[])
ev("session.error", message="HTTP 502")
got = line()
while got == "BUSY":
    got = line()
check(got == "ERR", f"C.1 ERR again after a cleared turn (got {got})")
w.kill(); cli.kill()


# ---- C.2: hold() with a fake Watch ---------------------------------------
class FakeWatch:
    evs: list = []
    def __init__(self, *a):
        self.sid, self.q = "S", asyncio.Queue()
        for e in FakeWatch.evs:
            self.q.put_nowait(e)
    async def start(self): return {}
    def stop(self): pass


async def run(evs, rescued):
    FakeWatch.evs = evs
    rd.Watch = FakeWatch
    d = object.__new__(rd.Dispatcher)
    d.st = {"T": {"state": "claimed", "by": "w", "fails": 0, "task": {}}}
    d.reg_rows, d.told, d.freed = [], set(), 0
    d.changed = asyncio.Condition()
    calls = {"rescue": 0, "reclaim": 0}
    async def rescue(host, name):
        calls["rescue"] += 1
        return rescued, "RESCUED rung=1" if rescued else "FAILED rung=3"
    async def reclaim(*a): calls["reclaim"] += 1
    class FL:
        async def _record(self, row): pass
    d.fl = FL()
    d.rescue, d.reclaim = rescue, reclaim
    d.spawned = lambda t: {"slot": "w", "box": "cj07wsl", "sid": "S"}
    d.lock = d.unlock = lambda *a: None
    d.refresh = lambda: None
    async def wc(): await asyncio.sleep(3600)
    d.wait_change = wc
    t = asyncio.create_task(d.hold("T"))
    await asyncio.sleep(0.3)
    t.cancel()
    return calls, d.reg_rows

c, rows = asyncio.run(run(["ERR"], True))
check(c == {"rescue": 1, "reclaim": 0} and [r["event"] for r in rows] == ["rescue"],
      f"C.2 ERR -> exactly one rescue, RESCUED keeps holding {c}")
c, rows = asyncio.run(run(["ERR"], False))
check(c == {"rescue": 1, "reclaim": 1}, f"C.2 FAILED -> reclaimed (strike) {c}")
c, rows = asyncio.run(run(["BUSY"], True))
check(c["rescue"] == 0, f"C.2 no ERR -> no rescue {c}")
print("ALL PASS" if not fails else f"{fails} FAIL")
sys.exit(1 if fails else 0)
