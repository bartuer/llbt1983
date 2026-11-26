#!/usr/bin/env python3
"""167 F: luna vs DSF on the 166 57-case set -- quality + calls + office.js call failure rate.

  python3 fair_compare.py [ARM=BOXES ...]
  default: dshc57.luna=c00..c08,c17  dshc57.H-MGF4-D4=cj01..cj10  dshc57.mai=c00..c08,c17

Per arm, over the NEWEST run dir per box (rerun trace per (rep,case) wins, 166 ojs_calls.py rule):
  pass      ledger verdict PASS / graded rows (askbench-eval/dshc.<tag>.off.rN/shard.*/ledger.jsonl)
  llm/case  model calls after the last query.started (trace kind llm.* / model.* request events)
  ojs/case  tool.completed mcp__xlsx_js__excel_interact_document after the last query.started
  ojsfail%  ojs calls whose output does not start with "Script executed successfully"
  wall      ledger wall_s mean
"""
import collections, json, subprocess, sys
from concurrent.futures import ThreadPoolExecutor

PROBE = r'''
import json,glob,sys,os
T="mcp__xlsx_js__excel_interact_document"; tag=sys.argv[1]
for d in sorted(glob.glob("/workspace/ssg-sim/pair_%s_*" % tag))[-1:]:
    for f in sorted(glob.glob(d+"/r*/off/traces/*/aserver/*/trace.jsonl"), key=os.path.getmtime):
        ev=[json.loads(l) for l in open(f) if l.strip()]
        qs=[i for i,e in enumerate(ev) if e.get("kind")=="query.started"]
        ev=ev[qs[-1]:] if qs else ev
        r=f[len(d)+1:].split("/")[0]; case=f.split("/traces/")[1].split("/")[0].rsplit("-",1)[0]
        o=[str(e.get("output","")) for e in ev if e.get("kind")=="tool.completed" and e.get("toolName")==T]
        llm=sum(1 for e in ev if e.get("kind") in ("llm.request","llm.call.started","model.request","llm.started"))
        print(json.dumps({"t":"trace","r":r,"case":case,"n":len(o),
              "f":sum(not x.startswith("Script executed successfully") for x in o),"llm":llm}))
for g in glob.glob("/workspace/askbench-eval/dshc.%s.off.r*/shard.*/ledger.jsonl" % tag):
    r=g.split(".off.")[1].split("/")[0]
    for l in open(g):
        if l.strip():
            j=json.loads(l); print(json.dumps({"t":"led","r":r,"case":j["case"].split("/")[-1],
              "v":j.get("verdict"),"wall":j.get("wall_s"),"calls":j.get("calls")}))
'''

def probe(box, tag):
    try:
        p = subprocess.run(["ssh", "-o", "BatchMode=yes", "-o", "ConnectTimeout=8", box, "python3", "-", tag],
                           input=PROBE, capture_output=True, text=True, timeout=240)
        return [json.loads(l) for l in p.stdout.splitlines() if l.startswith("{")]
    except Exception:
        return []

ONLY30 = set("""analyze-data_120,analyze-data_130,analyze-data_148,analyze-data_177,analyze-data_203,analyze-data_209,analyze-data_235,analyze-data_242,analyze-data_293,analyze-data_314,analyze-data_382,analyze-data_392,analyze-data_411,analyze-data_415,analyze-data_429,analyze-data_440,analyze-data_447,analyze-data_46,analyze-data_484,analyze-data_525,analyze-data_76,analyze-data_96,collection-coverage_2,collection-coverage_5,collection-coverage_71,commanding_6,formula-hard_14,formula-hard_30,formula-sof_74,moonshot-basic_36""".split(","))
ONLY = ONLY30 if "--only30" in sys.argv else None
ALL192 = "--all" in sys.argv
L57 = set(open("/workspace/cluster/.github/REPL/166.legs/launch.sh").read().split('ONLY="', 1)[1].split('"', 1)[0].split(","))

def arm(tag, boxes):
    with ThreadPoolExecutor(10) as ex:
        res = list(ex.map(lambda b: probe(b, tag), boxes))
    tr, led = {}, {}
    for rows in res:
        for d in rows:
            k = (d["r"], d["case"].split("__")[-1])
            if ONLY and k[1] not in ONLY:
                continue
            (tr if d["t"] == "trace" else led)[k] = d
    led = {k: d for k, d in led.items() if (k[1] in L57) or ALL192}   # 167: count exactly the 57 x 2
    # 167 (user 14:23Z): per CASE over the 57, not per run over 114.  A case's value = mean of its reps.
    def per_case(rows, f):
        by = collections.defaultdict(list)
        for (r, c), d in rows.items():
            v = f(d)
            if v is not None:
                by[c].append(v)
        return {c: sum(v) / len(v) for c, v in by.items()}
    pr = per_case(led, lambda d: 1.0 if d.get("v") == "PASS" else 0.0 if d.get("v") in ("FAIL", "ERROR") else None)
    llm = per_case(tr, lambda d: d["llm"]); ojs = per_case(tr, lambda d: d["n"]); fl = per_case(tr, lambda d: d["f"])
    wall = per_case(led, lambda d: d.get("wall") if isinstance(d.get("wall"), (int, float)) else None)
    m = lambda x: sum(x.values()) / max(len(x), 1)
    return (f"{tag:22s} cases={len(pr)}/57  pass={sum(pr.values()):.1f}/{len(pr)} ({100*m(pr):.1f}%)  "
            f"llm/case={m(llm):.2f} ojs/case={m(ojs):.2f} ojsfail={100*sum(fl.values())/max(sum(ojs.values()),1):.1f}%  "
            f"wall={m(wall):.0f}s")

ODSP = ["c00", "c01", "c02", "c03", "c04", "c05", "c06", "c07", "c08", "c17"]
CJ = [f"cj{i:02d}" for i in range(1, 11)]
specs = [a for a in sys.argv[1:] if not a.startswith("--")] or [f"dshc57.luna={','.join(ODSP)}", f"dshc57.H-MGF4-D4={','.join(CJ)}",
                         f"dshc57.mai={','.join(ODSP)}"]
print("gpt-6.1-sol (Chi ref, 57x2): ojs/case 2.45 (old30 2.2)  ojsfail 11.1%" + ("   [--only30: 30 old cases]" if ONLY else ""))
for s in specs:
    tag, boxes = s.split("=", 1)
    print(arm(tag, boxes.split(",")))
