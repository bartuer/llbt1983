# Retro 100-142: cj05_w3g5_orch share (104 109 110 135 142)
No new bench was run for this retro.  The evidence is the ledgers, plan MEASURED lines and git.

| plan | Goal claimed | measured evidence | verdict | code still live (file:flag, default) | keep/remove/fix | repos |
|---|---|---|---|---|---|---|
| 104 h30 34-case review | DONE 7/7 | askbench-eval h30.case/README.jsonl (34 dirs, offp_miss tags); fix.archive/104.h30.34.case.review.md | kept win (knowledge only) | none | keep (doc only) | askbench-eval, cluster |
| 109 agentic rubric -> answer-first gold | DONE 4/4 (Phase V HALT 2/3) | S5.ref.tsv 44 rows; AF==REF 44/44; pilot 9/10; s5-ask-value-review.md: ask does not help (S5 17 vs 18, S6 join 4/8 vs 8/8, 1.77x tok, 1.36x wall) | grader = kept win; ask value = negative on S5 | prg-ask.sh:CTXCORE_ASK_MODE (unset=answer); bin/container-up.sh writes corpus.on.askmode=${CTXCORE_ASK_MODE_ON:-auto} | keep the AF grader; keep ASK_MODE=auto (the 110 E gain is measured with it); close Phase V as ABORT (superseded by 139 bypass + 141) | cluster, askbench-eval |
| 110 h30c agentic rubric hc | 3/3 | E.1 h110e1.onx 28/34 vs onx 23/34, offp 19/34, same AF grader; askmode-off output is byte-identical (jest) | kept win (+5, above the noise band) | OA askmode slot in ctxcore-officejs.js (6 refs) | keep | OfficeAgent, cluster |
| 135 ojs RBCB hc + beat cloud | 3/4 (W6 strict bar NOT MET) | w5 FINAL +0.039 vs cloud .822; W6: ojs 35/36/37 of 43 per run, pooled .837, CI lo < 0; H: OA b7ffde029ce flips cc28 2/2, ms115 1/2, controls 8/8 | kept win on the mean; strict per-run bar open (carried to wave 7, not reached) | OA ctxcore-officejs.js FREEZE, CHART, MATCH FORMAT rules (always on, no flag) | keep FREEZE + CHART; MATCH FORMAT (H.3) flipped 0, so it is inert prompt text: remove in 141 F | OfficeAgent |
| 142 trigger targets w7z3 | 2/3 closed | w142z (EAEval a0ecdf43539): bypass fired on 28 (< 40), accuracy 47=47, REGRESS ms150/ms67, wall +6.7%; T3 NOCORPUS 11 -> 0 (19cdf318) | WIDE = negative; T3 = kept fix | prg-ask.sh: PRG_ASK_BYPASS_WIDE + PRG_ASK_SHEET + lane file .bypasswide (default 0), about 30 lines at l.448-490; test T1.2 rows | remove WIDE + SHEET + .bypasswide in 141 F; keep PRG_ASK_BYPASS (139, -14 s/case where it fires) | cluster |

## Flags handed to 141 Phase F (cj03)
- REMOVE PRG_ASK_BYPASS_WIDE, PRG_ASK_SHEET, $CTXCORE_POINTER.bypasswide, plus the T1.2 / T1_TSV rows of
  prg/test/ask-139-bypass.test.sh (cedf83c1, b163829e).  Measured negative.
- REMOVE the OA MATCH FORMAT rule text (b7ffde029ce H.3).  It flipped 0 targets and only adds prompt tokens.
- KEEP CTXCORE_ASK_MODE=auto, the askmode slot, PRG_ASK_BYPASS (139), FREEZE, CHART.

## What worked / what cost too much / never again
- Worked: one model-free grader (AF), checked against the rubric before the hill climb (109 G3 pilot), so every later
  climb (110, 135) was measured on a grader we trusted.
- Cost too much: the 135 "beat cloud on one run" bar.  It needed x3 pools to tell a .015 delta from noise, and
  wave 6 never closed it.  109 Phase V and the 142 WIDE widening each added flags that were measured flat or negative.
- Never again: a lever without a pre-registered touched-case set and a fire-count target.  Also never leave a
  measured-negative flag in code; remove it in the same plan that measured it.
