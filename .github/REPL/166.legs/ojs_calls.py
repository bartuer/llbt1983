#!/usr/bin/env python3
"""166 G5: office.js tool calls per case for one bench tag, from the aserver traces on cj01..cj10.

  python3 ojs_calls.py TAG [--max X] [--max-fail PCT]   e.g. ojs_calls.py dshc57.H-MGF4 --max 2.0 --max-fail 10

Counts tool.completed mcp__xlsx_js__excel_interact_document after the LAST query.started of each
trace (the trace replays earlier conversations sharing a conv id; 163 compare.py rule).
A call FAILED when its output does not start with "Script executed successfully".
Prints `TAG rN cases=n ojs=N ojs/case=x fail=y%` per rep and `ALL ojs/case=x fail=y%`;
exit 0 iff ALL ojs/case <= --max AND ALL fail% <= --max-fail (each only when given).
gpt-6.1-sol reference (Chi, same 57 x 2): 2.45 ojs/case (2.2 old30, 2.7 new27), fail 11.1%."""
import json, os, subprocess, sys

PROBE = r'''
import json,glob,sys,os
T="mcp__xlsx_js__excel_interact_document"; tag=sys.argv[1]
for d in sorted(glob.glob("/workspace/ssg-sim/pair_%s_*" % tag))[-1:]:
    for f in sorted(glob.glob(d+"/r*/off/traces/*/aserver/*/trace.jsonl"), key=os.path.getmtime):   # rerun = newer, wins
        ev=[json.loads(l) for l in open(f) if l.strip()]
        qs=[i for i,e in enumerate(ev) if e.get("kind")=="query.started"]
        ev=ev[qs[-1]:] if qs else ev
        r=f[len(d)+1:].split("/")[0]; case=f.split("/traces/")[1].split("/")[0].rsplit("-",1)[0]
        o=[str(e.get("output","")) for e in ev if e.get("kind")=="tool.completed" and e.get("toolName")==T]
        print(json.dumps({"r":r,"case":case,"n":len(o),"f":sum(not x.startswith("Script executed successfully") for x in o)}))
'''

def main():
    a = sys.argv[1:]
    if not a:
        sys.exit(__doc__)
    tag = a[0]; mx = float(a[a.index("--max") + 1]) if "--max" in a else None
    mf = float(a[a.index("--max-fail") + 1]) if "--max-fail" in a else None
    rows = {}
    # 169: OJS_BOXES (comma list, e.g. c00wsl,..,c17wsl for odsp); default cj01-10 (166)
    boxes = [b for b in os.environ.get("OJS_BOXES", "").split(",") if b] or [f"cj{i:02d}" for i in range(1, 11)]
    for box in boxes:
        p = subprocess.run(["ssh", "-o", "BatchMode=yes", "-o", "ConnectTimeout=8", box, "python3", "-", tag],
                           input=PROBE, capture_output=True, text=True, timeout=int(os.environ.get("OJS_TIMEOUT", "180")))
        for l in p.stdout.splitlines():
            d = json.loads(l); rows[(d["r"], d["case"])] = (d["n"], d["f"])   # newest trace per (rep, case) wins
    if not rows:
        sys.exit(f"{tag}: no traces")
    pct = lambda v: 100 * sum(f for _, f in v) / max(1, sum(n for n, _ in v))
    for r in sorted({k[0] for k in rows}):
        v = [x for k, x in rows.items() if k[0] == r]
        print(f"{tag} {r} cases={len(v)} ojs={sum(n for n, _ in v)} ojs/case={sum(n for n, _ in v)/len(v):.2f} fail={pct(v):.1f}%")
    v = list(rows.values()); allc = sum(n for n, _ in v) / len(v); allf = pct(v)
    print(f"ALL ojs/case={allc:.2f} fail={allf:.1f}%" + (f" max={mx}" if mx is not None else "")
          + (f" max-fail={mf}%" if mf is not None else ""))
    sys.exit(0 if (mx is None or allc <= mx) and (mf is None or allf <= mf) else 1)

main()
