# RBCB gain ledger: code commits → accuracy / latency / askbench effort (d1b 10-27 → 11-01)

Suite rbcb09, 161 graded cases (170 minus 9 vllm), onx arm, gpt-6.1-sol. Baseline is d1b (2026-10-27).
Commits are counted since 2026-10-27 and bucketed by the first full run whose stack contains them
(`git merge-base --is-ancestor` against that run's stack sha: cluster cc09fac2 / d86926ac / 654e88e8, OA d445b4c5cb / a2e0ebd560 / 5d233bd112).
- **prg**: cluster `.github/skills/prg`.
- **ctxcore**: OfficeAgent `dki_research/excel_agent_ghcp_container`.
- **bin2md**: `origin/master`.

Askbench effort is every `askbench-eval/rbcb09.*` iteration, bucketed by its first ledger run timestamp:
- **runs** is the number of iterations; **rows** is the number of ledger rows (smokes, flip reruns and repeats included).
- **agent-h** is the sum of `wall_s`.
- offp, the cloud reference arm, is listed separately.

| stage (full-run gate) | prg | ctxcore | bin2md | PASS /161 (a/o/p) | Δ acc | median wall | Δ wall | askbench runs / rows / agent-h |
|---|---|---|---|---|---|---|---|---|
| 0 d1b 10-27 | – | – | – | 95 (40/29/26) | – | 85.2 s | – | 4 / 198 / 5.4 |
| 1 w5z134 10-28 | 4 | 4 | 0 | 113 (44/36/33) | **+18** | 62.5 s | **−24%** | 15 / 540 / 11.5 |
| 2 w5final 10-29 | 3 | 4 | 0 | 125 (45/37/43) | **+12** | 64.3 s | +1% | 35 / 567 / 13.5 (+offp 6.3) |
| 3 w6final ×3 10-29 | 7 | 3 | 1 | 128.3 (129/130/126) | +3.3 (noise) | 64.8–69.5 s | +3..8% | 44 / 713 / 16.1 (+offp 1.3) |
| 4 w7→144 10-30..11-01 | 15 | 5 | 6 | touched only, = w6 | ≈0 | −4% paired | ≈ −4% | 18 / 421 / 11.9 |
| **total** | **29** | **16** | **7** | **95 → 128.3** | **+33 (+20.6 pts)** | 85 → ~66 s | **≈ −20%** | **116 / 2439 / 65.9** |

Δ wall is the change in summed wall time, paired by case against d1b. Stage 4 accuracy is on touched cases only: w7z3 95/113 equals w6 r1's 95; 141F scored 33/41 against w6's 31.3 with 0 regressions; in the 144 same-hour pair, 141F scored 31 against the w7z3 setting's 30.

## Commits by stage

**Stage 1: w5z134 (plans 134 B and 135 B, mostly write rules), +18**
- prg 00208b11: 135 B.1, edit an existing workbook object (shapes, CF, trendline, freeze) in place
- prg f850b198: 135 B2, generic write rules (strip footnote markers, target the selection sheet)
- prg 8d606f92: 135 B4, recognize implicit lookup columns in write hints
- prg ed6efb2a: 128 C.3, test fix only
- OA 9ac85a4972: ctxcore skill, how-to questions are answered step by step in chat (else-qa)
- OA 8a98f34dc7: ctxcore skill, "for each row write X" becomes an in-place calculated column
- OA 775e10d272: 135 B.1, the officejs apply step carries the IN PLACE rule
- OA d445b4c5cb: ctxcore skill, "X for each Y" becomes one AVERAGEIFS/SUMIFS row per Y

**Stage 2: w5final (134 Z2, 135 F/G, 132 Y1b), +12, of which plan is +10**
- prg a82c5690: 135 G.2a, a value→range/tier lookup carries a band write rule
- prg 4951cd60: 136 B2.3b, native chart handoff and numeric findings
- prg 3e326930: 136 B2.4b, keep collection-coverage_25 word frequencies refreshable
- OA 2e87f335a1: 135 F, cihc-bench passes the selection through case.json (it was being dropped)
- OA f9d40b6cc4: 132 Y1b, commitRows grid-commit fix (14 error cells after recalc)
- OA 08c80fdbc3: 135 G.2b, the next step of an officejs chart ask carries a CHART rule
- OA a2e0ebd560: 135 G.2c, the next step after a staged t_group targets the asked sheet

**Stage 3: w6final ×3 (128 D/Y, 132 W6, 135 H, 136 W6B), +3.3, inside run noise**
- prg 5f04324b, 8b6e1071, 1cb31e7a: 136 W6B, plan-kind specs, the no-corpus out-spec task, a transcript-only corpus
- prg 37f4cffe, 98ceaafd, db23b931, ba02d7e1: 128 D/Y.1, ask memory isolated per iter, batched and cached (170→37 ms)
- OA bdb9d303cd: 128 D, ask memory scope tied to the CLI process
- OA b7ffde029c: 135 H, office.js writer rules (FREEZE, MATCH FORMAT, CHART)
- OA 5d233bd112: 132 W6A, a stacked block's title carried into its table summary
- bin2md 5e00446: 132 W6B, stacked same-header blocks become their own SQL tables

**Stage 4: w7 / 141F / 144–146 / 151, accuracy ≈0, wall ≈ −4%**
- Kept, faster:
  - prg 5198d727, 195ceb5c, 3526e26f, 62c0a6d4: 139 SIMPLE bypass, about −14 s on each case where it fires
  - prg fa97837f: 145 C.2, bypass skips asks that name a formula (fixes baseline-compete_13)
  - prg 5b9ba287: 141 D.1, label scan 2.6–11 s → 0.03–0.09 s
  - prg 28a975c4: 141 D.5, fixes the misplaced GROUP BY/ORDER BY/LIMIT tail (removes 19/458 syntax-error retries)
  - bin2md 4bbfac7: 141 B joincand, −15% corpus wall, output byte-identical
- Measured negative and removed:
  - prg 0f7f2259, 4bfdf268, bin2md 94c278e: 140 batch SQL, saved 0 s (SQL ≤0.012 s per ask)
  - prg cedf83c1, b163829e: 142 WIDE bypass, 2 regressions, wall +6.7%
  - OA 3028002560, 32448c87dd: 141 C/E, gate FAIL
- Cleanup, no behavior change:
  - prg 574ae140: 141F, 34 dead flags deleted
  - prg 5bf5406c, 41be8449: branches with zero fires deleted
  - prg 91f22b6a: tests only
  - OA c938e99bb2, 5f4ddcb506: inert or never-benched rules deleted
  - OA 0a5149eb0b: SKILL.md wording trim
  - bin2md 89fed34, 63e7369, 56435a2, cfad6d1: docs, symlink, test-only

Readout:
- **Where the accuracy came from.** Stages 1–2 (plans 134 and 135: prg write rules plus the ctxcore skill and next-rules) carry +30 of the +33. Stage 3 adds about +3, about the size of the run-to-run noise (126–130). Stage 4 holds accuracy and adds no measurable gain.
- **Where the latency came from.** Almost all of it appeared at stage 1, as 12.4 → 8.8 s per model call. The number of calls went **up**, 1256 → about 1420, so this was not fewer turns. Endpoint speed varies (144 measured 15 s/call in the same hour on both arms), so read the −20% as an upper bound for the code's share. The only latency number that is code-only is stage 4's paired same-hour control (144): neutral to −4%.
- **Effort.** About 66 agent-hours of askbench and 2439 ledger rows. Stage 1 cost about 0.6 agent-h per PASS gained, stage 2 about 1.1, stage 3 about 5. Stage 4 cost 11.9 agent-h for no accuracy gain; it bought the 4% latency gain and 3 negative results that were then deleted (140, 142, 141C/E).
- **Cloud 6.1** (146 cases both sides ran): we pass 114.3 against cloud's 107.2. We are ahead on plan (+6.8) and ojs (+0.7) but just under on assert (40.3 vs 40.7), so the "beat cloud on every kind" goal is NOT MET.

Sources:
- EAEval_Codebase `report/w5.rbcb.md`, `report/w5.final.md`, `report/w6.final.md`, `report/w7.final.md`.
- The wall and call figures are recomputed from `askbench-eval/rbcb09.*/shard.*/ledger.jsonl`, paired by case against d1b.
