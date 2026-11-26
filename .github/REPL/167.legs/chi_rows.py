#!/usr/bin/env python3
"""167: Chi DSFEval20261110 ("With latest prompt change") rows on the 166 57-case set, same metrics as
fair_compare.py: pass, llm/case (llm.call.started after the last query.started), ojs/case
(tool.completed mcp__xlsx_js__excel_interact_document), ojs fail % (output not "Script executed
successfully").  Arms printed: substrate-dsf-high, gpt61-sol-default (sonnet dropped, user 14:2xZ).
  python3 chi_rows.py [--only30]"""
import glob, json, sys, zipfile, collections
D = "/workspace/datasets/dshc/chiz.DSFEval20261110/With latest prompt change"
T = "mcp__xlsx_js__excel_interact_document"
sub = json.load(open("/workspace/cluster/.github/REPL/166.legs/subset.json"))["cases"]
want = {c.split("/")[-1] if isinstance(c, str) else c.get("id") for c in sub}
L57 = open("/workspace/cluster/.github/REPL/166.legs/launch.sh").read().split('ONLY="', 1)[1].split('"', 1)[0].split(",")
O30 = """analyze-data_120,analyze-data_130,analyze-data_148,analyze-data_177,analyze-data_203,analyze-data_209,analyze-data_235,analyze-data_242,analyze-data_293,analyze-data_314,analyze-data_382,analyze-data_392,analyze-data_411,analyze-data_415,analyze-data_429,analyze-data_440,analyze-data_447,analyze-data_46,analyze-data_484,analyze-data_525,analyze-data_76,analyze-data_96,collection-coverage_2,collection-coverage_5,collection-coverage_71,commanding_6,formula-hard_14,formula-hard_30,formula-sof_74,moonshot-basic_36""".split(",")
keep = set(O30 if "--only30" in sys.argv else L57)
if "--set" in sys.argv: keep = set(open(sys.argv[sys.argv.index("--set")+1]).read().split())
acc = collections.defaultdict(lambda: collections.defaultdict(lambda: collections.Counter()))   # arm -> case -> sums
for zp in sorted(glob.glob(D + "/*.zip")):
    z = zipfile.ZipFile(zp); n = set(z.namelist())
    stem = next(x for x in n if x.count('/') == 1 and x.endswith('/')).rstrip('/')
    for x in json.loads(z.read(f'{stem}/pass-rate.json'))['executions']:
        cid = f"{x.get('canonicalDataset')}_{x.get('queryIndex')}"
        if cid not in keep:
            continue
        arm = x['caseName'].rsplit('-', 1)[0]; a = acc[arm][cid]
        a["runs"] += 1; a["pass"] += bool(x.get("verdict") is True)
        t = f"{stem}/{x['caseName']}/agent-conversation/logs/trace.jsonl"
        if t not in n:
            a["notrace"] += 1; continue
        ev = [json.loads(l) for l in z.read(t).decode(errors="replace").splitlines() if l.startswith("{")]
        qs = [i for i, e in enumerate(ev) if e.get("kind") == "query.started"]
        ev = ev[qs[-1]:] if qs else ev
        o = [str(e.get("output", "")) for e in ev if e.get("kind") == "tool.completed" and e.get("toolName") == T]
        a["traces"] += 1; a["llm"] += sum(e.get("kind") == "llm.call.started" for e in ev)
        a["ojs"] += len(o); a["fail"] += sum(not s.startswith("Script executed successfully") for s in o)
print(f"Chi DSFEval20261110 'With latest prompt change', per case over {len(keep)} (rep mean)")
for arm, cs in sorted((k, v) for k, v in acc.items() if 'sonnet' not in k):   # user 14:2xZ: no sonnet row
    t = lambda c, k: c[k] / max(c["traces"], 1)
    n = len(cs)
    pas = sum(c["pass"] / max(c["runs"], 1) for c in cs.values())
    llm = sum(t(c, "llm") for c in cs.values()) / n; ojs = sum(t(c, "ojs") for c in cs.values()) / n
    fail = sum(c["fail"] for c in cs.values()) / max(sum(c["ojs"] for c in cs.values()), 1)
    print(f"chi.{arm:24s} cases={n}/{len(keep)}  pass={pas:.1f}/{len(keep)} ({100*pas/n:.1f}%)  llm/case={llm:.2f} ojs/case={ojs:.2f} ojsfail={100*fail:.1f}%")
