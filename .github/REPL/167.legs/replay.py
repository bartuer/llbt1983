#!/usr/bin/env python3
"""167 C.3 -- DSF replay legs.  Only --smoke for now (D.1 adds the replay).

--smoke --arm deepseek: two identical ~2k-token chat requests in a row to the official
DeepSeek API (OpenAI-compatible).  PASS iff call 2 reports usage.prompt_cache_hit_tokens > 0.

Key: $DEEPSEEK_API_KEY, else ~/.fleet/secrets/deepseek.key (mode 600, never committed; C.2).
Model: --model (default deepseek-flash: the official id per 167 B.1, serves DeepSeek-V4.1-Flash-1017).
Exit 0 PASS, 1 FAIL, 2 no key / setup error.  Stdlib only.
"""
import argparse, json, os, sys, time, urllib.request, urllib.error

ARMS = {"deepseek": "https://api.deepseek.com/chat/completions"}


def key():
    k = os.environ.get("DEEPSEEK_API_KEY", "").strip()
    p = os.path.expanduser(os.environ.get("DEEPSEEK_KEY_FILE", "~/.fleet/secrets/deepseek.key"))
    if not k and os.path.isfile(p):
        k = open(p).read().strip()
    return k, p


def call(url, k, model, prompt):
    body = json.dumps({"model": model, "max_tokens": 8, "temperature": 0,
                       "messages": [{"role": "system", "content": prompt},
                                    {"role": "user", "content": "Reply with the single word OK."}]}).encode()
    req = urllib.request.Request(url, body, {"Content-Type": "application/json", "Authorization": f"Bearer {k}"})
    t = time.time()
    with urllib.request.urlopen(req, timeout=120) as r:
        j = json.load(r)
    return j.get("usage") or {}, time.time() - t


def smoke(a):
    k, p = key()
    if not k:
        print(f"smoke: NO KEY ($DEEPSEEK_API_KEY unset, {p} missing) -- 167 C.1/C.2 not done", file=sys.stderr)
        return 2
    # ~2k tokens of fixed text (unique per run so call 1 is a cold miss; call 2 must hit it)
    seed = f"167-smoke {time.time_ns()}\n"
    prompt = seed + " ".join(f"row{i} region=R{i % 7} amount={i * 37 % 1000}" for i in range(400))
    try:
        u1, s1 = call(ARMS[a.arm], k, a.model, prompt)
        time.sleep(a.gap)
        u2, s2 = call(ARMS[a.arm], k, a.model, prompt)
    except urllib.error.HTTPError as e:
        print(f"smoke: HTTP {e.code} {e.read()[:300]!r}", file=sys.stderr)
        return 2
    except (urllib.error.URLError, OSError) as e:   # e.g. TLS EOF = egress to the host blocked on this box
        print(f"smoke: NO ROUTE to {ARMS[a.arm]}: {e}", file=sys.stderr)
        return 2
    for n, u, s in ((1, u1, s1), (2, u2, s2)):
        print(f"call{n} {s:.2f}s prompt_tokens={u.get('prompt_tokens')} "
              f"prompt_cache_hit_tokens={u.get('prompt_cache_hit_tokens')} "
              f"prompt_cache_miss_tokens={u.get('prompt_cache_miss_tokens')}")
    ok = (u2.get("prompt_cache_hit_tokens") or 0) > 0
    print(f"call2 prompt_cache_hit_tokens>0 {'PASS' if ok else 'FAIL'}")
    return 0 if ok else 1


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--smoke", action="store_true")
    ap.add_argument("--arm", default="deepseek", choices=sorted(ARMS))
    ap.add_argument("--model", default="deepseek-flash")
    ap.add_argument("--gap", type=float, default=2.0, help="seconds between the two calls")
    a = ap.parse_args()
    if not a.smoke:
        ap.error("only --smoke exists yet (167 D.1 adds the replay)")
    sys.exit(smoke(a))


if __name__ == "__main__":
    main()
