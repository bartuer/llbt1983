#!/usr/bin/env python3
"""51 B.4 + B.3 regression (was /tmp/strike_test.py).
B.1: a claimed task at strikes >= 2 is not re-held (a0cfc89).
B.3: fleet._record posts one room line per (unit, event, box) per 60 s,
     while every registry row still lands (strikes() counts rows).
Run from the repo root: python3 .github/REPL/test/51.dispatch.flood.py"""
import asyncio, importlib.util, sys, time
sys.path.insert(0, "bin")
spec = importlib.util.spec_from_file_location("rd", "bin/room-dispatch.py")
rd = importlib.util.module_from_spec(spec)
argv, sys.argv = sys.argv, ["x"]
spec.loader.exec_module(rd)
sys.argv = argv
import fleet
fails = 0


def check(ok, what):
    global fails
    fails += not ok
    print("PASS" if ok else "FAIL", what)


class R:
    def final(self, st, t): return False


async def holds(strikes):
    d = object.__new__(rd.Dispatcher)
    d.room = R(); d.st = {"T": {"state": "claimed", "by": "w", "fails": 0, "task": {}}}
    d.reg_rows = [{"unit": "T", "event": "reclaimed"}] * strikes
    n = {"hold": 0}
    async def hold(t): n["hold"] += 1; await asyncio.sleep(0)
    async def wc(): await asyncio.sleep(3600)
    d.hold, d.wait_change = hold, wc
    t = asyncio.create_task(d._drive("T")); await asyncio.sleep(0.2); t.cancel()
    return n["hold"]

a, b = asyncio.run(holds(2)), asyncio.run(holds(0))
check(a == 0 and b > 0, f"B.1 strikes=2 holds={a}, strikes=0 holds={b}")

# B.3: a reclaim loop firing 1000x in one "minute", then once after the window
rows, posts, clock = [], [], [0.0]
fleet._hub = lambda cmd, inp=None: rows.append(inp)
async def fake_sh(*a): posts.append(a[3])
fleet.sh = fake_sh
fleet.time.monotonic = lambda: clock[0]
fleet._POSTED.clear()
async def loop():
    for _ in range(1000):
        await fleet._record({"unit": "T", "event": "reclaimed", "box": "c09", "note": "GONE"})
        clock[0] += 0.05                       # 1000 x 50 ms = 50 s
    await fleet._record({"unit": "T", "event": "hitl", "box": "c09"})
    clock[0] += 11
    await fleet._record({"unit": "T", "event": "reclaimed", "box": "c09", "note": "GONE"})
asyncio.run(loop())
check(len(rows) == 1002, f"B.3 registry rows all land: {len(rows)}/1002")
check(len(posts) == 3, f"B.3 room lines <= 2/min + hitl: {len(posts)} {posts}")
check("+999" in posts[-1], "B.3 the post after the window carries the suppressed count")
print("ALL PASS" if not fails else f"{fails} FAIL")
sys.exit(1 if fails else 0)
