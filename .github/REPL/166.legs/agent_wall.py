#!/usr/bin/env python3
"""166 E: per-run agent wall = span of the last queryId in the aserver trace.jsonl (excludes setup/grade). Run per box -> /tmp/w166.<host>.jsonl."""
import glob,json,os
from datetime import datetime
o=open('/tmp/w166.%s.jsonl'%os.uname()[1],'w')
for f in glob.glob('/workspace/ssg-sim/pair_dshc57.*/r[12]/off/traces/S5__*/aserver/*/trace.jsonl'):
    # cj03 166/B reused one aserver conversation for a whole shard: span the LAST queryId only (this case's turn)
    p=f.split('/'); q={}; last=None
    for l in open(f,errors='replace'):
        try: e=json.loads(l)
        except Exception: continue
        if e.get('queryId') and e.get('timestamp'): q.setdefault(e['queryId'],[]).append(e['timestamp']); last=e['queryId']
    ts=q.get(last,[])
    if len(ts)<2: continue
    t=[datetime.fromisoformat(x.replace('Z','+00:00')).timestamp() for x in ts]
    o.write(json.dumps({'arm':p[3].split('_')[1].split('.')[1],'rn':p[4],'case':p[7].rsplit('-',1)[0].replace('S5__','S5/'),'mt':os.path.getmtime(f),'wall':max(t)-min(t),'nq':len(q)})+'\n')
