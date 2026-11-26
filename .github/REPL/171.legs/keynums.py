#!/usr/bin/env python3
"""171.legs/keynums.py CASE_DIR PB -- the numbers each turn's ask names, found in the turn's workbook + answer.

svb (oracle values from 160.playbook.svb.md / fin-check): HTM loss FY2022 15160 ($M), loss/equity 94.7 %, GAO bank
CET1 denominator 17034 (89 %), uninsured share 95.5 %, 9 Mar outflow 40 ($B) = 2.9 x cash.
scout: no fixed numbers -- reports sheet count, the quadrant sheet presence and the spearman value if written.
Prints one TSV line per turn: turn, hits (which oracle values appear in the turn's sheets.json or answer.md), sheets.
Pure: reads runs/*/sheets.json + answer.md only."""
import glob, json, re, sys
C, pb = sys.argv[1], sys.argv[2]
ORACLE = {"svb": {"HTM loss 15160": [r"15[,]?160"], "94.7%": [r"94\.7", r"0\.947"], "CET1 17034": [r"17[,]?034"],
                  "89%": [r"\b89(\.0)?\s?%", r"0\.89\b"], "uninsured 95.5%": [r"95\.5", r"0\.955"],
                  "outflow/cash 2.9x": [r"\b2\.9\d?\b"]},
          "scout": {"quadrant": [r"quadrant", r"leader", r"opportunit"], "spearman": [r"spearman", r"-?0\.\d{2,}"],
                    "gap": [r"\bgap\b", r"no implementation", r"无实现"]}}[pb]
for r in sorted(glob.glob(f"{C}/runs/*")):
    sh = json.load(open(f"{r}/sheets.json")) if glob.glob(f"{r}/sheets.json") else []
    txt = json.dumps(sh, ensure_ascii=False) + "\n" + (open(f"{r}/answer.md").read() if glob.glob(f"{r}/answer.md") else "")
    hits = [k for k, pats in ORACLE.items() if any(re.search(p, txt, re.I) for p in pats)]
    names = [s.get("sheet") for s in sh if isinstance(s, dict) and s.get("values") and not str(s.get("sheet")).startswith(("ctxcore_", "Sheet1"))]
    print("\t".join([r.rsplit("/", 1)[1], f"{len(hits)}/{len(ORACLE)}", ",".join(hits) or "-", str(len(names)), ",".join(names)[:120]]))
