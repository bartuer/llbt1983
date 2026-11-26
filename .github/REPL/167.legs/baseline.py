#!/usr/bin/env python3
"""167 A.1 -- Substrate DSF telemetry baseline (read-only, stdlib only).

Collect mode (run ON a box; read-only):
    python3 baseline.py [--box NAME] > baseline.<box>.tsv
  Walks /workspace/ssg-sim/pair_dshc*/r*/off/traces/*/aserver/*/ and writes one
  TSV row per DSF case.  Logs and perf.json are cumulative per container, so
  each request is owned by the smallest log holding it (see owners()).
    perf.json   sessions started in the case's request window: tokens input /
                cache_read / output, provider_duration_ms, duration_ms
    llm-request.log + llm-response.log, per call:
                TTFT = first response chunk ts - request ts
                usage chunk prompt_tokens (+ cached tokens if a provider sends them)
                prefix share = common-prefix chars of json(messages) vs the
                previous request in the same conversation (calls 2..n)
  Then one `#lserver` line from /workspace/L-server/server.jsonl*:
    dsf_req      = unique *_IN requestIds whose model names deepseek
    rate_limited = those DSF requests that logged `Rate limited` at least once

  The fleet run streams this file over ssh stdin, so nothing is installed:
    ssh cj01 python3 - --box cj01 < baseline.py > baseline.cj01.tsv

Summary mode (orchestrator):
    python3 baseline.py --summary baseline.*.tsv
"""
import glob
import json
import os
import re
import socket
import sys
from datetime import datetime

ROOT = "/workspace/ssg-sim"
LSERVER = "/workspace/L-server"
COLS = ["box", "run", "case", "calls", "in", "cache_read", "out",
        "provider_ms", "overall_ms", "prompt_tok", "cached_tok",
        "prefix_chars", "follow_chars", "ttft_ms"]


def ts_ms(s):
    return datetime.fromisoformat(s.replace("Z", "+00:00")).timestamp() * 1000


def common_prefix(a, b):
    lo, hi = 0, min(len(a), len(b))
    while lo < hi:  # binary search on slice equality: fast in C
        mid = (lo + hi + 1) // 2
        if a[:mid] == b[:mid]:
            lo = mid
        else:
            hi = mid - 1
    return lo


def read_jsonl(path):
    with open(path, encoding="utf-8", errors="replace") as f:
        for line in f:
            line = line.strip()
            if not line:
                continue
            try:
                yield json.loads(line)
            except ValueError:
                continue


def usage_of(raw):
    for chunk in raw.split("\n\n"):
        chunk = chunk.strip()
        if not chunk.startswith("data:") or '"usage"' not in chunk:
            continue
        try:
            u = json.loads(chunk[5:].strip()).get("usage")
        except ValueError:
            continue
        if u:
            return u
    return None


REQ_ID = re.compile(r'"type":"request","requestId":"([^"]+)"')


def request_ids(d):
    with open(os.path.join(d, "llm-request.log"), encoding="utf-8",
              errors="replace") as f:
        return [m.group(1) for m in (REQ_ID.search(l[:300]) for l in f) if m]


def owners(dirs):
    """aserver logs are CUMULATIVE per container (case k's log repeats cases
    1..k-1; MEASURED cj08: 5329 request lines, 929 unique ids).  A request
    belongs to the smallest log holding it = the case that made it."""
    ids = {d: request_ids(d) for d in dirs}
    own = {}
    for d in sorted(dirs, key=lambda d: len(ids[d])):
        for rid in ids[d]:
            own.setdefault(rid, d)
    return own


def case_row(box, d, own):
    reqs = []  # (requestId, ts_ms, messages_json, model)
    for o in read_jsonl(os.path.join(d, "llm-request.log")):
        if o.get("type") != "request" or own.get(o.get("requestId")) != d:
            continue
        p = o.get("payload") or {}
        reqs.append((o["requestId"], ts_ms(o["timestamp"]),
                     json.dumps(p.get("messages"), sort_keys=True,
                                ensure_ascii=False),
                     o.get("model") or p.get("model") or ""))
    if not reqs or not any("deepseek" in r[3] for r in reqs):
        return None
    mine = {r[0] for r in reqs}
    first, usage = {}, {}
    rpath = os.path.join(d, "llm-response.log")
    if os.path.exists(rpath):
        for o in read_jsonl(rpath):
            rid = o.get("requestId")
            p = o.get("payload") or {}
            if rid not in mine or p.get("responseType") != "chunk":
                continue
            if rid not in first:
                first[rid] = ts_ms(o["timestamp"])
            raw = (p.get("body") or {}).get("raw") or ""
            if '"usage"' in raw:
                u = usage_of(raw)
                if u:
                    usage[rid] = u
    ttft, ptok, ctok, otok = [], 0, 0, 0
    for rid, t0, _, _ in reqs:
        if rid in first:
            ttft.append(str(int(first[rid] - t0)))
        u = usage.get(rid) or {}
        ptok += u.get("prompt_tokens") or 0
        otok += u.get("completion_tokens") or 0
        ctok += (u.get("prompt_cache_hit_tokens")
                 or (u.get("prompt_tokens_details") or {}).get("cached_tokens")
                 or 0)
    pre = fol = 0
    for i in range(1, len(reqs)):
        pre += common_prefix(reqs[i - 1][2], reqs[i][2])
        fol += len(reqs[i][2])
    # perf.json is cumulative too: sum only the sessions that started inside
    # this case's request window.
    perf = json.load(open(os.path.join(d, "perf.json")))
    lo, hi = reqs[0][1] - 5000, reqs[-1][1]
    pin = pcr = pout = pms = oms = 0
    for sess in (perf.get("sessions") or {}).values():
        if not lo <= ts_ms(sess["started_at"]) <= hi:
            continue
        t = sess.get("totals") or {}
        tk = t.get("tokens") or {}
        pin += tk.get("input", 0)
        pcr += tk.get("cache_read", 0)
        pout += tk.get("output", 0)
        pms += t.get("provider_duration_ms", 0)
        oms += sess.get("duration_ms") or 0
    parts = d.split(os.sep)
    t = parts.index("traces")
    run = parts[t - 3] + "/" + parts[t - 2]  # pair_dir/rN
    return [box, run, parts[t + 1], len(reqs), pin or ptok, pcr, pout or otok,
            pms, oms, ptok, ctok, pre, fol, ",".join(ttft)]


def lserver_counts():
    """DSF requests (unique *_IN requestId whose model names deepseek) and how
    many of them hit `Rate limited` at least once.  Other models' 429s (claude,
    gpt) share the log and are excluded."""
    model, limited = {}, set()
    for path in glob.glob(os.path.join(LSERVER, "server.jsonl*")):
        for o in read_jsonl(path):
            rid = o.get("requestId")
            if str(o.get("msg", "")).endswith("_IN") and rid:
                model[rid] = str(o.get("model", ""))
            if "Rate limited" in str(o.get("error", "")):
                limited.add(rid)
    dsf = {r for r, m in model.items() if "deepseek" in m}
    return len(dsf & limited), len(dsf)


def collect(box):
    print("\t".join(COLS))
    pat = os.path.join(ROOT, "pair_dshc*", "r*", "off", "traces", "*",
                       "aserver", "*")
    dirs = [d for d in sorted(glob.glob(pat))
            if os.path.exists(os.path.join(d, "perf.json"))
            and os.path.exists(os.path.join(d, "llm-request.log"))]
    own = owners(dirs)
    for d in dirs:
        try:
            row = case_row(box, d, own)
        except Exception as e:  # one bad trace must not kill the box
            print("#skip\t%s\t%s" % (d, e), file=sys.stderr)
            continue
        if row:
            print("\t".join(map(str, row)))
    rl, dsf = lserver_counts()
    print("#lserver\t%s\trate_limited=%d\tdsf_req=%d" % (box, rl, dsf))


def pct(xs, q):
    xs = sorted(xs)
    return xs[min(len(xs) - 1, int(q * len(xs)))] if xs else 0


def summary(paths):
    rows, rl, dsf, boxes = [], 0, 0, set()
    for p in paths:
        for line in open(p, encoding="utf-8"):
            f = line.rstrip("\n").split("\t")
            if f[0] == "#lserver":
                rl += int(f[2].split("=")[1])
                dsf += int(f[3].split("=")[1])
                continue
            if f[0] == "box" or f[0].startswith("#"):
                continue
            r = dict(zip(COLS, f))
            rows.append(r)
            boxes.add(r["box"])
    n = len(rows)
    if not n:
        print("cases=0")
        return 1

    def s(k):
        return sum(int(r[k]) for r in rows)

    ttft = [int(x) for r in rows for x in r["ttft_ms"].split(",") if x]
    share = 100.0 * s("prefix_chars") / max(1, s("follow_chars"))
    print("cases=%d cache_read=%d prefix_share=%.1f%% ttft_p50=%.1fs "
          "ttft_p90=%.1fs" % (n, s("cache_read"), share,
                              pct(ttft, .5) / 1000, pct(ttft, .9) / 1000))
    print("boxes=%d calls=%d calls/case=%.1f in/case=%d cache_read/case=%d "
          "out/case=%d provider_ms/case=%d overall_ms/case=%d "
          "usage_cached_tok=%d ttft_n=%d" % (
              len(boxes), s("calls"), s("calls") / n, s("in") / n,
              s("cache_read") / n, s("out") / n, s("provider_ms") / n,
              s("overall_ms") / n, s("cached_tok"), len(ttft)))
    print("lserver rate_limited=%d dsf_req=%d per_1k_dsf=%.0f" % (
        rl, dsf, 1000.0 * rl / max(1, dsf)))
    return 0


def main(argv):
    if argv and argv[0] == "--summary":
        return summary(argv[1:])
    box = argv[argv.index("--box") + 1] if "--box" in argv else \
        socket.gethostname()
    collect(box)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
