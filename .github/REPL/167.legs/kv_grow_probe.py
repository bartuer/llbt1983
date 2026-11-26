#!/usr/bin/env python3
"""167 A: agent-style KV prefix reuse probe (NOT an identical-repeat test).
Each call = previous messages + a NEW ~1k-token tail, like an agent loop.  Reports TTFT,
prompt_tokens and cached_tokens.  With KV prefix reuse, cached ~= previous prompt and TTFT
stays flat as the context grows.  A 'cold' call with the same total size but a fresh random
prefix is sent for contrast.  Per the user rule 08:05Z, NEVER run it against dsf; use it on
a control model or on an external DS source.
usage: kv_grow_probe.py MODEL [BASE_WORDS=30000] [STEPS=5]"""
import json, os, random, sys, time, urllib.request
URL = os.environ.get("LSERVER", "http://localhost:11434") + "/v1/chat/completions"
model = sys.argv[1]; base = int(sys.argv[2]) if len(sys.argv) > 2 else 30000
steps = int(sys.argv[3]) if len(sys.argv) > 3 else 5
if model in ("dsf", "deepseek-v4.1-flash", "custom-substrate-dev-deepseek-v41-flash-1017-ft"):
    sys.exit("refused: 167 rule -- no Substrate DSF traffic (shared with the hill climb)")
d = "/usr/share/dict/words"
W = open(d).read().split() if os.path.exists(d) else [f"w{i}" for i in range(5000)]
rnd = random.Random(int(time.time()))
txt = lambda n: " ".join(rnd.choice(W) for _ in range(n))
def call(msgs):
    b = json.dumps({"model": model, "stream": True, "max_tokens": 8, "stream_options": {"include_usage": True},
                    "messages": msgs}).encode()
    for k in range(3):
        try:
            t0 = time.time(); ttft = None; u = None
            with urllib.request.urlopen(urllib.request.Request(URL, b, {"content-type": "application/json"}), timeout=300) as s:
                for l in s:
                    l = l.decode().strip()
                    if not l.startswith("data:") or l == "data: [DONE]": continue
                    j = json.loads(l[5:])
                    if ttft is None and j.get("choices"): ttft = time.time() - t0
                    if j.get("usage"): u = j["usage"]
            return ttft, u
        except Exception as e:
            print(f"# {e}; retry 65s", flush=True); time.sleep(65)
    sys.exit(2)
def cached(u): return (u.get("prompt_tokens_details") or {}).get("cached_tokens", u.get("prompt_cache_hit_tokens", "-"))
print("kind step ttft_s prompt_tokens cached_tokens new_tokens")
msgs = [{"role": "system", "content": txt(base)}]; prev = 0
for i in range(1, steps + 1):
    msgs = msgs + [{"role": "user", "content": txt(800) + " Reply OK."}]
    t, u = call(msgs); P = u["prompt_tokens"]
    print("grow", i, f"{t:.2f}", P, cached(u), P - prev, flush=True); prev = P
    msgs.append({"role": "assistant", "content": "OK"}); time.sleep(2)
t, u = call([{"role": "system", "content": txt(int(base * prev / max(u['prompt_tokens'],1)) + 800 * steps)},
             {"role": "user", "content": "Reply OK."}])
print("cold", "-", f"{t:.2f}", u["prompt_tokens"], cached(u), u["prompt_tokens"], flush=True)
