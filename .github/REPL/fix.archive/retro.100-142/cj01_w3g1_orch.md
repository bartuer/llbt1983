# Retro 100-142: cj01_w3g1_orch share (118 121 123 125 139)
No new bench was run for this retro.  Evidence: plan Goal lines, fix.archive/1{18,21,23,25}*.md, and the live
`prg-ask NNN <wi>` stderr lines grepped from every case trace of rbcb09 w6final r1 (161 cases, c01-c05,c08 traces)
and w7z3 r1 (113 cases, c00-c08 traces), joined to the askbench-eval ledgers.  Baseline PASS rate: w6final r1
129/161 = 80%, w7z3 95/113 = 84%.  A "fired" count shows the code is live.  It is NOT an ablation.

| plan | Goal claimed | measured evidence | verdict | code still live (prg-ask.sh, default) | keep/remove/fix | repos |
|---|---|---|---|---|---|---|
| 118 hc3b ask+ctxcore climb | 2/4 (G1 3/8, G3 MISS) | fix.archive/118.hc3b.climb.md; rbcb fired: A.1 151/161 (79% PASS), A.2 23 (65%), A.3 3, B.2 20 (80%), **B.1 0/161 + 0/113** | A.1/B.2 = live, neutral-to-win (on-rate); A.2 below base; B.1 dead on rbcb (never ran live in 118 either) | A.1 prefix strip (none), A.2 cached-formula commit, A.3 PRG_ASK_FORMULA_WARN=1, B.1 PRG_ASK_RANK=1, B.2 PRG_ASK_ROUTE=1 | keep A.1, B.2 (fold, no env); keep A.3 warn (diagnostic); **remove B.1 rank SQL (non-model-plan path) unless 123 A.1 needs it**; A.2 -> 141F review | cluster |
| 121 af03 candidate climb | 3/3 DONE (c3 37/41, c3r2 38/41 > offp 34/41) | 124 Z 38da255b, askbench-eval aa430763d | kept win (af03) | A.1-A.3 out spec, PRG_ASK_OUTSPEC=1 (ask-shape.js --out); 0 `WARN 121/A` in either run; .out not visible in traces | keep; fold PRG_ASK_OUTSPEC (no measured off-reason) | cluster |
| 123 hc3b G1 follow-up | 2/4 (G1 3/8, G3 lost 2) | fix.archive/123.hc3b.followup.md; rbcb fired: A.1 2 (2/2 PASS), A.2 39 (64%), A.3 1 (ms40 FAIL in both runs) | A.1 = credited win (mb138, ad70); A.2 = below base, and it cost f125 (.905->.153, B.2 ablation); A.3 = never helped on rbcb | A.1 (PRG_ASK_RANK=1 model-plan path), A.2 PRG_ASK_LABEL_COLS=3 + labels.k, A.3 format route (no env) | keep A.1; **A.2 -> fix or remove** (only measured loss of this group, 64-65% PASS when fired vs 80-84% base); A.3 remove candidate (1 fire, 0 PASS) | cluster |
| 125 hc3b climb 2 | 3/5 (G1 18/44 < 19, G5 MISS) | fix.archive/125.hc3b.climb2.md; rbcb fired: **A.1 0/161 + 0/113**, D.1 14 (78%), E.1 20 (80%), E.2 3 (1 PASS) | A.1 dead on rbcb (model-plan + KPI/dashboard words + raw projection); D.1/E.1 at base rate; E.2 tiny | A.1 PRG_ASK_RAWPROJ=1, E.1 fill rule, E.2 PRG_ASK_REPORT=1 (+ ctxcore --apply readers of meta.raw_projection / report) | keep D.1, E.1; A.1 + E.2 = hc3b-only levers: keep only if 126/h105 owner shows a credited hc3b flip, else remove (two code paths + ctxcore readers) | cluster, OfficeAgent (ctxcore reader) |
| 139 SQL bypass in ask | 1/3 -> see Z below | A: classify 161+140 rows (EAEval 90d03b23a9, e58025261f); B: 5198d727 test 15/0; Z (this retro, from w7z3): 62 cases fired `139 B.1` | latency win, accuracy neutral; 1 open flip | PRG_ASK_BYPASS=0 + lane file corpus.on.bypass (+ _CELLS 60 / _COLS 30 / _TABLES 1) | keep; flip default ON after the bc13 rerun holds (then drop the lane file); remove _WIDE (142, cj05) | cluster |

## 139 Z (Z.1/Z.2 from existing ledgers, no new bench)
- Touched cases = the 62 rbcb cases where `prg-ask 139 B.1: SIMPLE -> prg-only` fired in w7z3 r1 (all 139/140/141 on).
- Accuracy: 49/62 PASS in w7z3 vs 49/62 w6final r1.  Vs w6final r1-r3 (PASS >= 2 of 3):
  - REGRESS baseline-compete_13 (P P P -> F, 48.8 s): **no rerun exists**.
  - REGRESS moonshot-basic_67 (P P P -> F): rerun w7z3e = PASS, w142z = FAIL (WIDE on) -> 1 of 2 reruns PASS = noise-band case.
  - GAIN moonshot-basic_124.
- Wall_s median/p90: w7z3 75.1/143.0 vs w6final 79.8/138.9; offp 46.5/75.6.  Paired median gap to offp: 25.9 s vs 31.5 s
  (lower) -> the latency half of G3 PASSES.  Calls median 9 vs 10.
- Verdict: gate PENDING one x1 rerun of baseline-compete_13 (budget rule: repeat only the flipped case).  This is the
  same 4-case flip rerun that has waited for c00_wave's go since 10-31.  Default stays OFF until then.

## Flags handed to 141 Phase F (cj03)
- REMOVE candidates (0 fires on 274 rbcb traces): 118 B.1 non-model-plan rank SQL (PRG_ASK_RANK branch at prg-ask.sh
  ~2332; keep the 123 A.1 model-plan branch that shares the flag), 125 A.1 PRG_ASK_RAWPROJ + its ctxcore reader.
  Owner of the call: 141F (needs a hc3b/h105 check from the 126 owner; zero-fire on rbcb is not proof of zero value).
- FIX-OR-REMOVE: 123 A.2 PRG_ASK_LABEL_COLS / leading label cols (65% PASS when fired, the measured f125 loss).
- FOLD (default on, drop the env read): PRG_ASK_OUTSPEC, PRG_ASK_ROUTE, PRG_ASK_FORMULA_WARN, PRG_ASK_REPORT if kept.
- PRG_ASK_BYPASS: KEEP, default flips with 139 Z; then container-up.sh stops writing corpus.on.bypass.

## What worked / what cost too much / never again
- Worked: the 118 lesson "a credited delta must have its live stderr line" (123 G4, 125 G3).  It is why this retro
  can count fires per case across 274 traces in minutes.  It is also how 139 Z came from w7z3 with no new leg.
- Cost too much: four hc3b climbs (118/123/125, then 126) on one 44-case set with x1 runs.  Each round credited 2-3
  flips, and the next round lost others (cc50, f125, cc62).  The deltas still in code are mostly at the base pass rate on rbcb.
- Never again: a hill-climb delta keyed on case wording (KPI/dashboard, fill/highlight) without a fire-count on the
  main bench before merge.  118 B.1 and 125 A.1 shipped and never fire on rbcb.

## Update 11-01 (after 143 R2)
- 141F 574ae140 folded PRG_ASK_BYPASS onto CTXCORE_POINTER: bypass is ON by default in the shipped setting.
- moonshot-basic_67 PASS in w7zf -> noise, closed.  baseline-compete_13 is not in the 141F touched 41 and is still the only
  139 flip with no rerun; plan 139 Z.1 stays open on that one x1 case.
