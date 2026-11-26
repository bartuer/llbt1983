import json,glob,datetime as dt,re,sys,statistics as st
def T(s): return dt.datetime.fromisoformat(s.replace("Z","+00:00"))
seen=set(); rows=[]
for f in sorted(glob.glob("pair_dshc*/r*/off/traces/*/aserver/*/llm-request.log"), key=lambda p: len(open(p).read())):
    req=[]; 
    for l in open(f):
        j=json.loads(l)
        if j["requestId"] in seen: continue
        seen.add(j["requestId"]); req.append((j["requestId"],T(j["timestamp"])))
    ft={}; pt={}
    for l in open(f.replace("request","response")):
        j=json.loads(l); r=j["requestId"]; p=j["payload"]
        if p.get("responseType")=="chunk":
            ft.setdefault(r,T(j["timestamp"]))
            m=re.search(r'prompt_tokens\\":(\d+)',json.dumps(p))
            if m: pt[r]=int(m.group(1))
    prev=None
    for r,t0 in req:
        if r in ft and r in pt:
            ttft=(ft[r]-t0).total_seconds(); P=pt[r]
            if prev and P>prev: rows.append((P,P-prev,ttft))
            prev=P
print("follow-up calls",len(rows))
def bucket(key,edges,name):
    print(f"\nTTFT median by {name}:")
    for lo,hi in zip(edges,edges[1:]):
        b=[r[2] for r in rows if lo<=key(r)<hi]
        if len(b)>=5: print(f"  {lo:>7}-{hi:<7} n={len(b):4d} ttft_p50={st.median(b):5.2f}s")
bucket(lambda r:r[0],[0,20000,40000,60000,80000,120000,10**7],"TOTAL prompt tokens")
# hold new-token count fixed, vary total
small=[r for r in rows if r[1]<2000]
print("\nnew tokens < 2000 only (should be ~flat if KV prefix reused):")
for lo,hi in [(0,30000),(30000,50000),(50000,70000),(70000,10**7)]:
    b=[r[2] for r in small if lo<=r[0]<hi]
    if len(b)>=5: print(f"  total {lo:>6}-{hi:<8} n={len(b):4d} ttft_p50={st.median(b):5.2f}s")
