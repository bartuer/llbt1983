import json, sys, time, urllib.request, concurrent.futures as cf
segs=[json.loads(l) for l in open("sys.argv[1]")]
SYS="""You classify ONE spoken turn of a live Teams meeting (speech recognition, fragments). Bartuer Zhou is the PRESENTER demoing his system (a chat-driven meeting assistant, playbooks, remote boxes); others are guests. Classes:
command = an instruction for the system to act now (start/stop/run/pause/show/open/send ...)
question = an information question
bug = a report that the meeting system itself misbehaves (no answer, wrong, stuck, broken)
demo = the presenter narrating or explaining what is being demoed / design ideas
unrelated = chatter not about the meeting topic (family, logistics, greetings, people talking to each other)
to_assistant = true only if the turn is addressed to the assistant/system (not to another person).
Reply with JSON only: {"class":..., "to_assistant":bool, "confidence":0..1}"""
def one(i,s,ctx):
    body={"model":"gpt-6.1-sol","reasoning_effort":"low","messages":[{"role":"system","content":SYS},
      {"role":"user","content":"Context:\n"+ctx+"\n\nLAST turn:\n"+s["speaker"]+": "+s["text"]}],
      "response_format":{"type":"json_schema","json_schema":{"name":"k1","strict":True,"schema":{"type":"object","additionalProperties":False,
        "required":["class","to_assistant","confidence"],"properties":{"class":{"type":"string","enum":["command","question","bug","demo","unrelated"]},
        "to_assistant":{"type":"boolean"},"confidence":{"type":"number"}}}}}}
    t=time.time()
    r=urllib.request.Request("http://localhost:11434/v1/chat/completions",json.dumps(body).encode(),{"content-type":"application/json","x-lserver-backend":"ghe"})
    try: o=json.load(urllib.request.urlopen(r,timeout=60)); c=json.loads(o["choices"][0]["message"]["content"])
    except Exception as e: c={"class":"ERR","err":str(e)[:100]}
    c["ms"]=int((time.time()-t)*1000); return i,c
with cf.ThreadPoolExecutor(3) as ex:
    fs=[ex.submit(one,i,s,"\n".join(x["speaker"]+": "+x["text"] for x in segs[max(0,i-3):i])) for i,s in enumerate(segs)]
    res=dict(f.result() for f in fs)
for i,s in enumerate(segs):
    c=res[i]; print(json.dumps({"i":i,"ts":s["ts"][11:19],"sp":s["speaker"],"text":s["text"][:90],**c},ensure_ascii=False))
