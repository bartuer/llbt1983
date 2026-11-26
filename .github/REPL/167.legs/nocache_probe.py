#!/usr/bin/env python3
"""167 A: evidence that Substrate DSF does no prefix (KV) caching.
Same ~112k-token prompt sent 3x in a row through the box lserver to one model.
A caching backend reports usage.prompt_tokens_details.cached_tokens > 0 on call 2+
and its billed unit (context_token_model_iu) drops; DSF reports neither and TTFT stays flat.
usage: nocache_probe.py MODEL [WORDS=40000]   (positive control: gpt-54-mini)"""
import json, os, random, sys, time, urllib.request
URL = os.environ.get("LSERVER", "http://localhost:11434") + "/v1/chat/completions"
model = sys.argv[1]; n = int(sys.argv[2]) if len(sys.argv) > 2 else 40000
random.seed(7)
d = "/usr/share/dict/words"
words = open(d).read().split() if os.path.exists(d) else [f"w{i}" for i in range(5000)]
txt = " ".join(random.choice(words) for _ in range(n))
def call():
    b = json.dumps({"model": model, "stream": True, "max_tokens": 8, "stream_options": {"include_usage": True},
                    "messages": [{"role": "system", "content": txt}, {"role": "user", "content": "Reply OK."}]}).encode()
    t0 = time.time(); ttft = None; u = None
    with urllib.request.urlopen(urllib.request.Request(URL, b, {"content-type": "application/json"}), timeout=300) as s:
        for l in s:
            l = l.decode().strip()
            if not l.startswith("data:") or l == "data: [DONE]": continue
            j = json.loads(l[5:])
            if ttft is None and j.get("choices"): ttft = time.time() - t0
            if j.get("usage"): u = j["usage"]
    return ttft, u
print("model call ttft_s prompt_tokens cached_tokens billed_ctx_iu")
for i in range(1, 4):
    for k in range(3):
        try: t, u = call(); break
        except Exception as e: print(f"# call{i} {e}; retry in 65s", flush=True); time.sleep(65)
    else: sys.exit(2)
    c = (u.get("prompt_tokens_details") or {}).get("cached_tokens", u.get("prompt_cache_hit_tokens", "-"))
    print(model, i, f"{t:.2f}", u.get("prompt_tokens"), c, u.get("context_token_model_iu", "-"), flush=True)
    time.sleep(3)
