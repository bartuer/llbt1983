#!/usr/bin/env python3
"""164 A: per-case office.js error rows (JSONL) from DSFEval case dirs or control traces.
usage: rca.py CASE_DIR... | --zip-dir STEM_DIR | --control DIR"""
import glob, json, os, re, sys

def norm(code, msg):
    m = re.sub(r'(["\'`]).*?\1', '<x>', msg or '')
    m = re.sub(r'\d+(\.\d+)?', 'N', m)
    return f"{code} {m}".strip()[:80]

def trace_rows(paths):
    calls = failed = 0; errs = []
    for p in paths:
        for l in open(p, errors='replace'):
            try: e = json.loads(l)
            except ValueError: continue
            if e.get('kind') != 'xlsx_js.excel_interact_document.completed': continue
            calls += 1
            if e.get('isSuccess') is False:
                failed += 1
                errs.append({'code': e.get('errorCode'), 'type': e.get('errorType'),
                             'loc': e.get('errorLocation'), 'phase': e.get('phase')})
    return calls, failed, errs

def case_row(cd, verdicts, stem):
    case = os.path.basename(cd.rstrip('/'))
    arm = case.rsplit('-', 1)[0]
    r = {}
    try: r = json.load(open(os.path.join(cd, 'results.json')))
    except (OSError, ValueError): pass
    calls, failed, terrs = trace_rows(glob.glob(os.path.join(cd, 'agent-conversation/logs/trace.jsonl')))
    errs = []
    for t in r.get('trajectory') or []:
        sr = ((t.get('signal') or {}).get('scriptResponse')) or {}
        if sr.get('resultType') != 'errorResult': continue
        try: j = json.loads(sr.get('result') or '{}')
        except ValueError: j = {'message': sr.get('result')}
        if not isinstance(j, dict): j = {'message': str(j)}
        code = j.get('code') or j.get('name') or 'unknown'
        msg = (j.get('message') or '')[:300]
        loc = (j.get('debugInfo') or {}).get('errorLocation')
        errs.append({'code': code, 'type': j.get('name'), 'loc': loc, 'cls': norm(code, msg), 'msg': msg})
    if not errs:  # no trajectory text: fall back to trace telemetry
        errs = [dict(x, cls=f"{x['code']} @{x['loc']}", msg='') for x in terrs]
    rs = r.get('runSuccess')
    return {'zip': stem, 'bench': stem.split('-')[3] if stem.count('-') >= 3 else stem, 'arm': arm,
            'case': case, 'caseId': r.get('conversationId'), 'runSuccess': rs,
            'passed': verdicts.get(case, rs), 'calls': calls, 'failed': failed, 'errs': errs}

def verdicts_of(stem_dir):
    try: pr = json.load(open(os.path.join(stem_dir, 'pass-rate.json')))
    except (OSError, ValueError): return {}
    return {x['caseName']: x.get('verdict') for x in pr.get('executions', []) if 'caseName' in x}

def main(a):
    out = sys.stdout
    if a and a[0] == '--zip-dir':
        sd = a[1].rstrip('/'); stem = os.path.basename(sd); v = verdicts_of(sd)
        for cd in sorted(d for d in glob.glob(sd + '/*/') if re.search(r'-\d+/$', d)):
            out.write(json.dumps(case_row(cd, v, stem)) + '\n')
    elif a and a[0] == '--control':
        # --control ITER_GLOB TRACE_ROOT: ledger rows give verdict+calls (all 60);
        # traces (when the shard box is still in the fleet) give errs.
        for led in sorted(glob.glob(a[1] + '/shard.*/ledger.jsonl')):
            for r in map(json.loads, open(led)):
                rn = r['iter'].rsplit('.', 1)[1]
                pair = os.path.join(a[2], os.path.basename(r['run']).split('@')[0])
                tr = glob.glob(f"{pair}/{rn}/off/traces/{r['case'].replace('/', '__')}-*/aserver/*/trace.jsonl")
                calls, failed, terrs = trace_rows(tr) if tr else (r['calls'], None, [])
                errs = [dict(x, cls=f"{x['code']} @{x['loc']}", msg='') for x in terrs]
                out.write(json.dumps({'zip': 'control', 'bench': 'control', 'arm': 'off.' + rn,
                                      'case': r['case'], 'caseId': r['box'], 'runSuccess': None,
                                      'passed': r['verdict'] == 'PASS', 'calls': calls, 'failed': failed,
                                      'errs': errs, 'traced': bool(tr)}) + '\n')
    else:
        for cd in a:
            sd = os.path.dirname(os.path.abspath(cd))
            out.write(json.dumps(case_row(cd, verdicts_of(sd), os.path.basename(sd))) + '\n')

if __name__ == '__main__':
    main(sys.argv[1:])
