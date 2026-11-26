#!/bin/bash
# 166 D.1 judge: judge.sh ARM [BASE=dshc57.H-MGF4]  -> pass per rep (cli eval --ls), ojs/case + fail% (ojs_calls.py), KEEP|REVERT|PENDING
A=$1; B=${2:-$(cat "$(dirname "$0")/best.txt")}; H=$(dirname "$0")
cli eval --ls 2>/dev/null | grep -E "dshc\.$A\.off\.r[12] |dshc\.$B\.off\.r[12] " | awk '{print $2, $(NF-12)}'
a=$(python3 $H/ojs_calls.py $A); b=$(python3 $H/ojs_calls.py $B); echo "$a"; echo "$b"
python3 - "$A" "$B" <<PY
import re,sys
a="""$a"""; b="""$b"""
def reps(t): return {m[0]:(float(m[1]),float(m[2])) for m in re.findall(r' (r[12]) cases=\d+ ojs=\d+ ojs/case=([\d.]+) fail=([\d.]+)%',t)}
def allv(t): m=re.search(r'ALL ojs/case=([\d.]+) fail=([\d.]+)%',t); return float(m[1]),float(m[2])
ra,rb=reps(a),reps(b); (ca,fa),(cb,fb)=allv(a),allv(b)
both=all(ra[r][1]<rb[r][1] for r in ('r1','r2'))
print(f"VERDICT {sys.argv[1]} vs {sys.argv[2]}: fail {fa:.1f}% vs {fb:.1f}% (both reps down={both}), ojs/case {ca:.2f} vs {cb:.2f}",
      "->", "KEEP?" if both and ca<=cb+0.1 else "REVERT", "(check pass >= 49/57 per rep above)")
PY
