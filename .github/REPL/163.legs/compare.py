#!/usr/bin/env python3
"""163 F: dsh163 (dsh + extracted ojs prompt) vs MGF4r2 (OA wserver) on dshc.only30 x 2 repeats.

  python3 compare.py --base dshc30.H-MGF4r2 --arm dsh163 [--cache DIR] [--refresh]

Sources (stdlib only; ssh BatchMode to the bench boxes, cached as JSON under --cache):
  base  pass/model-calls  $ASKBENCH_EVAL/dshc.<base>.off.rN/shard.*/ledger.jsonl   (cli eval --ls)
        ojs calls/errors  cj01..cj10:/workspace/ssg-sim/pair_<base>_*/rN/off/traces/S5__<id>-*/aserver/*/trace.jsonl
                          tool.completed mcp__xlsx_js__excel_interact_document after the LAST query.started
                          (the aserver trace replays earlier conversations sharing a conv id -- 3 cases carry 25-30
                          query.started; only the last is this case)
  arm   pass              cj05:<Z>/al163.jsonl  (AL grade.py, same grader family as cli eval)
        ojs calls/errors  cj05:<Z>/runs/<id>/calls.jsonl (r1), runs/off-r2/<id>/calls.jsonl (r2)
        Z = /workspace/.cihc163m (dsh163) | /workspace/.cihc163bm (dsh163b)
Bars (plan 163 Goal): pass >= 30/30 on one repeat and >= 29/30 on the other; arm ojs calls/case <= 4.4
(MGF4r2.off.r2 ledger c/case), target < 4.0.  fail_rate is reported (table), not a bar.
Prints the table, then `PASS|FAIL r1=x/30 r2=y/30 calls/case=z fail_rate=w`; exit 0 iff PASS.
"""
import argparse, collections, glob, json, os, re, subprocess, sys

ARMS = {'dsh163': '/workspace/.cihc163m', 'dsh163b': '/workspace/.cihc163bm'}
ARM_BOX = 'cj05'
BOXES = [f'cj{i:02d}' for i in range(1, 11)]
EV = os.environ.get('ASKBENCH_EVAL', '/workspace/askbench-eval')
CALLS_MAX, CALLS_TARGET = 4.4, 4.0

BASE_PY = r'''
import json,glob
T="mcp__xlsx_js__excel_interact_document"
for f in glob.glob("r*/off/traces/*/aserver/*/trace.jsonl"):
    r=f.split("/")[0]; case=f.split("/")[3].split("__",1)[1].rsplit("-",1)[0]
    ev=[json.loads(l) for l in open(f)]
    qs=[i for i,e in enumerate(ev) if e.get("kind")=="query.started"]
    ev=ev[qs[-1]:] if qs else ev
    outs=[str(e.get("output",""))[:400] for e in ev if e.get("kind")=="tool.completed" and e.get("toolName")==T]
    errs=[o.split("\n",1)[1].strip()[:300] if "\n" in o else o for o in outs if o.startswith("Script execution failed")]
    print(json.dumps({"r":int(r[1:]),"id":case,"n":len(outs),"errs":errs}))
'''

ARM_PY = r'''
import json,glob,os
Z=os.environ["Z"]
for r,pat in ((1,Z+"/runs/*/calls.jsonl"),(2,Z+"/runs/off-r2/*/calls.jsonl")):
    for f in glob.glob(pat):
        if r==1 and "/runs/off-r" in f: continue
        L=[json.loads(l) for l in open(f) if l.strip()]
        print(json.dumps({"r":r,"id":f.split("/")[-2],"n":len(L),"errs":[str(d.get("err"))[:300] for d in L if not d.get("ok")]}))
g=Z+"/al163.jsonl"
for l in (open(g) if os.path.isfile(g) else []):
    d=json.loads(l); print(json.dumps({"r":int(d["r"]),"id":d["id"],"verdict":(d.get("g") or {}).get("verdict")}))
'''


def ssh(box, script, env=''):
    p = subprocess.run(['ssh', '-o', 'BatchMode=yes', '-o', 'ConnectTimeout=10', box, f'{env} python3 -'],
                       input=script, capture_output=True, text=True, timeout=300)
    return [json.loads(l) for l in p.stdout.splitlines() if l.startswith('{')]


def cached(cache, name, refresh, fn):
    f = os.path.join(cache, name + '.json')
    if not refresh and os.path.isfile(f):
        return json.load(open(f))
    v = fn()
    os.makedirs(cache, exist_ok=True)
    json.dump(v, open(f, 'w'))
    return v


def klass(e):
    """Error class: Office.js RichApi code / JS error family, numbers stripped."""
    s = e
    try:
        j = json.loads(e[e.index('{'):]) if e.lstrip().startswith('{') else None
        if j:
            s = j.get('message') or e
    except Exception:
        pass
    if "input array doesn't match" in s: return 'InvalidArgument: values array dims != range'
    if 'argument is invalid or missing' in s: return 'InvalidArgument: bad/missing argument'
    if 'is not available. Before reading' in s: return 'PropertyNotLoaded (read before load/sync)'
    if 'is not a function' in s: return 'TypeError: non-existent API (x is not a function)'
    if 'properties of undefined' in s or 'properties of null' in s: return 'TypeError: undefined object access'
    if 'not permitted for the current object' in s: return 'InvalidOperation: not permitted'
    if 'timed out' in s.lower() or 'timeout' in s.lower(): return 'Timeout'
    return re.sub(r'\d+', 'N', s.strip().split('\n')[0])[:60] or '(empty)'


def stats(rows, r):
    R = [x for x in rows if x['r'] == r and 'n' in x]
    n = sum(x['n'] for x in R)
    errs = [klass(e) for x in R for e in x['errs']]
    return {'cases': len(R), 'calls': n, 'cpc': n / len(R) if R else 0.0, 'fail': len(errs),
            'rate': len(errs) / n if n else 0.0, 'top': collections.Counter(errs).most_common(3)}


def base_ledger(base):
    out = {}
    for r in (1, 2):
        v, c = {}, {}
        for f in sorted(glob.glob(f'{EV}/dshc.{base}.off.r{r}/shard.*/ledger.jsonl')):
            for l in open(f):
                try:
                    d = json.loads(l)
                except Exception:
                    continue
                k = d.get('case')
                if d.get('verdict') in ('PASS', 'FAIL') or v.get(k) not in ('PASS', 'FAIL'):
                    v[k], c[k] = d.get('verdict'), d.get('calls')
        cs = [x for x in c.values() if isinstance(x, (int, float))]
        out[r] = {'pass': sum(x == 'PASS' for x in v.values()), 'n': len(v), 'mcalls': sum(cs) / len(cs) if cs else 0.0}
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--base', default='dshc30.H-MGF4r2')
    ap.add_argument('--arm', default='dsh163', choices=sorted(ARMS))
    ap.add_argument('--cache', default=os.path.expanduser('~/.cache/163compare'))
    ap.add_argument('--refresh', action='store_true')
    a = ap.parse_args()

    led = base_ledger(a.base)
    brows = cached(a.cache, 'base.' + a.base, a.refresh,
                   lambda: [x for b in BOXES for x in ssh(b, BASE_PY, f'cd "$(ls -d /workspace/ssg-sim/pair_{a.base}_* | tail -1)" &&')])
    arows = cached(a.cache, 'arm.' + a.arm, a.refresh, lambda: ssh(ARM_BOX, ARM_PY, f'Z={ARMS[a.arm]}'))

    print(f'163 F compare: arm={a.arm} ({ARM_BOX}:{ARMS[a.arm]}) vs base={a.base} (cli eval ledger + aserver traces cj01..cj10)')
    print(f"{'arm':10} {'rep':3} {'pass':>6} {'ojs calls':>9} {'ojs c/case':>10} {'model c/case':>12} {'failed':>6} {'fail_rate':>9}  top-3 error classes")
    res = {}
    for r in (1, 2):
        s = stats(brows, r); L = led[r]
        print(f"{a.base[-6:]:10} r{r:<2} {L['pass']:>3}/{L['n']:<2} {s['calls']:>9} {s['cpc']:>10.2f} {L['mcalls']:>12.2f} {s['fail']:>6} {s['rate']:>9.3f}  "
              + '; '.join(f'{k} x{v}' for k, v in s['top']))
    for r in (1, 2):
        s = stats(arows, r)
        g = {x['id']: x['verdict'] for x in arows if x['r'] == r and 'verdict' in x}
        p = sum(v == 'PASS' for v in g.values())
        res[r] = (p, len(g), s)
        print(f"{a.arm:10} r{r:<2} {p:>3}/{len(g):<2} {s['calls']:>9} {s['cpc']:>10.2f} {'-':>12} {s['fail']:>6} {s['rate']:>9.3f}  "
              + '; '.join(f'{k} x{v}' for k, v in s['top']))
    (p1, n1, s1), (p2, n2, s2) = res[1], res[2]
    calls = s1['calls'] + s2['calls']; cases = s1['cases'] + s2['cases']
    cpc = calls / cases if cases else 0.0
    fr = (s1['fail'] + s2['fail']) / calls if calls else 0.0
    bfr_n = sum(stats(brows, r)['fail'] for r in (1, 2)); bfr_d = sum(stats(brows, r)['calls'] for r in (1, 2))
    pass_ok = n1 == 30 and n2 == 30 and max(p1, p2) >= 30 and min(p1, p2) >= 29
    calls_ok = max(s1['cpc'], s2['cpc']) <= CALLS_MAX
    print(f"bars: pass {'ok' if pass_ok else 'MISS'} (>=30/30 + >=29/30); ojs calls/case {'ok' if calls_ok else 'MISS'} "
          f"(max rep {max(s1['cpc'], s2['cpc']):.2f} <= {CALLS_MAX}, target < {CALLS_TARGET}); "
          f"fail_rate {fr:.3f} vs base {bfr_n / bfr_d if bfr_d else 0:.3f} (reported)")
    v = 'PASS' if pass_ok and calls_ok else 'FAIL'
    print(f'{v} r1={p1}/{n1} r2={p2}/{n2} calls/case={cpc:.2f} fail_rate={fr:.3f}')
    return 0 if v == 'PASS' else 1


if __name__ == '__main__':
    sys.exit(main())
