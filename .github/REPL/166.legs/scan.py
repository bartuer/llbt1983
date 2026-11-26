#!/usr/bin/env python3
"""166 A: per (zip,arm,case) rows from Chi zips -> JSONL: id, arm, passed, calls (xlsx_js completed in trace).
usage: scan.py ZIP... > rows.jsonl"""
import json, re, sys, zipfile
for zp in sys.argv[1:]:
    z = zipfile.ZipFile(zp); n = set(z.namelist())
    stem = next(x for x in n if x.count('/') == 1 and x.endswith('/')).rstrip('/')
    pr = json.loads(z.read(f'{stem}/pass-rate.json'))
    for x in pr['executions']:
        c = x['caseName']; arm = re.sub(r'-\d+$', '', c)
        t = f'{stem}/{c}/agent-conversation/logs/trace.jsonl'
        calls = None
        if t in n:
            calls = 0
            for l in z.read(t).decode(errors='replace').splitlines():
                if '"xlsx_js.excel_interact_document.completed"' in l: calls += 1
        print(json.dumps({'zip': stem, 'arm': arm, 'case': c,
                          'id': f"{x.get('canonicalDataset')}_{x.get('queryIndex')}",
                          'passed': x.get('verdict'), 'calls': calls}))
