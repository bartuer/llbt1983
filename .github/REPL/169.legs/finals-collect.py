#!/usr/bin/env python3
"""169 report zip: on ONE box, turn this box's ssg-sim run dirs of a dshc192 iter into the AL regrade shape
(automode 01 H.1): OUT/<iter>/S5__<cid>/{final.xlsx,row.json,<stem>.response.json}.
  finals-collect.py OUT ITER RUNDIR [RUNDIR..]   e.g. /tmp/f dshc.dshc192.D12.off.r1 /workspace/ssg-sim/pair_..
row.json = the askbench ledger row (askbench-eval checkout on the box); final.xlsx = the pair runner's per-trace
stage <WSERVER_STAGE>/<trace>/<trace>-final.xlsx (newest trace of the case in that rep)."""
import glob, json, os, shutil, sys
out, it, runs = sys.argv[1], sys.argv[2], sys.argv[3:]
EV = os.environ.get("ASKBENCH_EVAL", "/workspace/askbench-eval"); ST = os.environ.get("WSERVER_STAGE", "/mnt/c/temp/wserver-leg")
led = {}
for f in glob.glob(f"{EV}/{it}/shard.*/ledger.jsonl"):
    for l in open(f):
        r = json.loads(l); led[r["case"]] = r
rn = it.split(".")[-1]; n = nf = 0
for rd in runs:
    td = os.path.join(rd, rn, "off")
    for p in glob.glob(f"{td}/*.response.json"):
        try: j = json.load(open(p))
        except ValueError: continue
        cid = (j.get("ssg_sim") or {}).get("case")
        if not cid: continue
        case = cid.replace("__", "/", 1)
        if case not in led or (led[case].get("run") or "").split("@")[0] != rd: continue
        d = os.path.join(out, it, cid); os.makedirs(d, exist_ok=True)
        shutil.copy2(p, d); json.dump(led[case], open(f"{d}/row.json", "w"), indent=1, sort_keys=True); n += 1
        tr = sorted(glob.glob(f"{td}/traces/{cid}-*"), key=os.path.getmtime)
        for t in reversed(tr):
            fin = os.path.join(ST, os.path.basename(t), os.path.basename(t) + "-final.xlsx")
            if os.path.exists(fin): shutil.copy2(fin, f"{d}/final.xlsx"); nf += 1; break
print(f"{it} {os.uname().nodename} legs={n} finals={nf}")
