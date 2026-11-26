#!/usr/bin/env python3
"""166 C: per-run office.js errors from dshc57 pair traces (last llm-request tool results).
Run on each bench box; writes /tmp/x166.<host>.jsonl.  Leg retries leave >1 trace: rank.py keeps the latest mtime."""
import glob,json,re,os
def norm(m):
    m=re.sub(r'(["\'`]).*?\1','<x>',m); m=re.sub(r'\d+(\.\d+)?','N',m); return m.strip()[:90]
out=open('/tmp/x166.%s.jsonl'%os.uname()[1],'w')
H='Script execution failed with error:'
for f in glob.glob('/workspace/ssg-sim/pair_dshc57.*/r[12]/off/traces/S5__*/aserver/*/llm-request.log'):
    p=f.split('/'); arm=p[3].split('_')[1].split('.')[1]; rn=p[4]; case=p[7].rsplit('-',1)[0].replace('S5__','S5/')
    last=None
    for l in open(f,errors='replace'):
        if '"type":"request"' in l[:120]: last=l
    if not last: continue
    try: msgs=json.loads(last)['payload']['messages']
    except Exception: continue
    # cj03 166/B reused one conversation per shard: only this case's turn = messages after the last user message
    u=max([i for i,m in enumerate(msgs) if m.get('role')=='user'] or [0]); msgs=msgs[u:]
    errs=[]
    for m in msgs:
        c=m.get('content')
        if m.get('role')!='tool' or not isinstance(c,str): continue
        i=c.find(H)
        if i<0: continue
        body=c[i+len(H):].strip()
        try: j=json.JSONDecoder().raw_decode(body)[0]
        except ValueError: j={'message':body.split('\n')[0]}
        if not isinstance(j,dict): j={'message':str(j)}
        code=j.get('code') or j.get('name') or 'unknown'; msg=(j.get('message') or '')[:300]
        errs.append({'code':code,'cls':norm(code+' '+msg),'msg':msg,'loc':(j.get('debugInfo') or {}).get('errorLocation')})
    out.write(json.dumps({'arm':arm,'rn':rn,'case':case,'pair':p[3],'mt':os.path.getmtime(f),'errs':errs})+'\n')
