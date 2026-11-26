#!/usr/bin/env bash
# repair 82969b: `cli eval --once` dashboard -- (1) RUN shard with no event for >10 min shows STALE,
# a fresh one stays RUN; (2) ledger with >6 run dirs collapses to ONE 'N runs (min..max)' line,
# <=6 still lists each run.  Offline: EvalView fed in-process.
set -euo pipefail
H=$(cd "$(dirname "$0")/../../.." && pwd)
python3 - "$H/bin/fleet.py" <<'PY'
import sys, time, importlib.util
s = importlib.util.spec_from_file_location("f", sys.argv[1]); m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
ts = lambda a: time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() - a))
v = m.EvalView(None)
for it, age in (("old.r1", 1800), ("new.r1", 30)):
    v.add({"schema": 1, "iter": it, "box": "bx", "shard": 1, "seq": 1, "event": "start", "total": 9, "ts": ts(age + 60)})
    v.add({"schema": 1, "iter": it, "box": "bx", "shard": 1, "seq": 2, "event": "question", "verdict": "PASS", "ts": ts(age)})
t = v.table(); print("\n".join(t))
row = lambda name: next(l for l in t if l.lstrip().startswith(name))
fail = 0
def ck(n, c):
    global fail; print(("ok   " if c else "FAIL ") + n); fail |= not c
blk = {t[i]: t[i + 1] for i in range(len(t) - 1) if t[i].startswith("[")}
ck("stale RUN -> STALE", " STALE " in blk["[2] old.r1"])
ck("fresh stays RUN", " RUN " in blk["[1] new.r1"])
ck("TOTAL RUN while any live", "RUN" in row("TOTAL"))
ck("rows() untouched (exit status)", {r["state"] for r in v.rows().values()} == {"RUN"})
v.ledger = {"big.r1": {(i,): {"verdict": "PASS", "run": f"/w/run.{i:03d}@bx"} for i in range(145)},
            "small.r1": {(i,): {"verdict": "PASS", "run": f"/w/run.s{i}@bx"} for i in range(3)}}
g = v.grades(); print("\n".join(g))
ck("145 runs collapse to one line", sum("big" in l or "run.0" in l for l in g) == 2 and any(l.strip() == "145 runs (run.000..run.144)" for l in g))
ck("<=6 runs listed", sum(l.startswith("    run run.s") for l in g) == 3)
import io, contextlib, asyncio
async def _d(_): return []
m._ew_discover = _d; buf = io.StringIO()
with contextlib.redirect_stdout(buf): asyncio.run(m._ew_snapshot(None, 80))
ck("--once frame has no ledger section (f25e76)", "-- ledger" not in buf.getvalue() and "    run " not in buf.getvalue())
print("PASS 58.eval-stale-flood" if not fail else "FAIL 58.eval-stale-flood"); sys.exit(fail)
PY
