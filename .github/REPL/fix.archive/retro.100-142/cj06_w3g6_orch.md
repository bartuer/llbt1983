# Retro 100-142: cj06_w3g6_orch share (105 111 136)
No new bench was run for this retro.  The evidence is the ledgers, plan MEASURED lines and git.

| plan | Goal claimed | measured evidence | verdict | code still live (file:flag, default) | keep/remove/fix | repos |
|---|---|---|---|---|---|---|
| 105 h30 hc | DONE 4/4 | askbench-eval c768448a2 h30.debug/verdict105e.md: hc1a 31/34, hc1b 30/34 raw (p=.688, NOISE); 32/34 both after CD gold fix 147689e7a5 (cd27, cd05); fix.archive/105.h30.hc.md | skill fix = kept win but small (CIH-04 F->P 2/2, +1 case); most of the gain = gold fix | OA 20c6ed1a7a ctxcore-officejs.js: `--apply` on an empty target -> ok:false "empty target" + one re-ask (l.~3695/3776, always on, no flag); tests ctxcore-apply97/readback99 | keep; bin/h30-pairs.py is a one-off (only self-referenced): archive; plan cites bin/debug-collect.py which does not exist: stale ref | OfficeAgent (bench branch), CD, askbench-eval, cluster |
| 111 h110 34-case review | DONE 6/6 | AL grader 5e6e0b26b + DS 343bda1: offp 19/34, r2.onx 23/34, e1.onx 28/34 (bench verdict 15/34 not comparable); `bin/h4-case-review.py --set h110 --check-all` re-run today: OK=34 FAIL=0 README_ROWS=34 | kept win (knowledge + tooling) | none (bin/h4-case-review.py 529 l. + h4-scenario-readme.py, still working) | keep | askbench-eval, DS, cluster |
| 136 llm judge / plan kind | W5 2/2; W6 1/2 | W5 C2 plan r1 45/67, r2 41/67 vs d1b 26/67; W6.1 MET paired146 114.3 vs cloud 107.2 (EAEval 4d263acfb6); W6.2 NOT MET assert 40.3 < 41; W6B smoke 1/5 (5f04324b), r2 8b6e1071 never smoked; w6final x3 on its targets: mb8 3/3, mb170 3/3, mb173 2/3, mb23 2/3, sv741 2/3 | C2 grounding + spec = kept win (+.28/+.22 vs d1b); B2.3 native chart = neutral (0 flips at 2/2); cc25 refreshable = kept win (2/2); W6B = never measured alone (ABORT) | ssg wserver_leg.py l.~1231/1251 `WSERVER_SOURCE_GROUNDING`, `WSERVER_WORKBOOK_SPEC` default **0**; ssg chart contract e60db9e/61defb0 (no flag); prg ask-shape.js W6B rules + cc25 (3e326930, no flag) | FIX: baseline ran both flags =1 via /workspace/w6final-launch.sh which is NOT in git -> default ON (or commit the recipe); keep cc25; B2.3 chart text: 141F decides (0 flips); W6B rules: 141D (cj02) | ssg_agent (61044da), cluster, EAEval |

## Flags handed to 141 Phase F (cj03)
- FIX (reproducibility): `WSERVER_SOURCE_GROUNDING` and `WSERVER_WORKBOOK_SPEC` default to 0 in ssg
  wserver_leg.py, but C2, w6final (129/130/126) and w6z132c all ran them =1 from an uncommitted launch script.
  A default bench launch today does not reproduce the baseline.  Make both default 1 (measured part of the best
  config) or set them in a committed bench recipe; then the flags can go.
- REVIEW: ssg B2.3 native-chart contract (e60db9e, 61defb0) flipped 0 at 2/2 (mb96 1/2): inert prompt text candidate.
- KEEP: OA empty-target apply check (105), cc25 refreshable rule (136 B2.4b).
- HYGIENE (c00, bench-manifest.sh): line 28 is a dead w5final PIN line overridden by line 32, and the pin-history
  comments are one 8 KB / 5 KB line (l.28, l.37); move history to fix.archive.

## What worked / what cost too much / never again
- Worked: fixing the grader and gold before climbing (105 gold fix, 111 AL grader); the "UNFAIR TODAY" review
  turned 15/34 into a true 28/34 and stopped us chasing grader noise.
- Cost too much: 136 W6B -- five targets, x2 smokes on one lane, a stall at 1/5, and the r2 fix landed with no
  measurement; the shared x3 Z then could not separate it from the env flags that ran in the same run.
- Never again: a baseline whose env lives in an uncommitted script, or a flag default that differs from the measured
  best config.  Every bench env goes in a committed recipe, and every lever is smoked before the next one lands.
