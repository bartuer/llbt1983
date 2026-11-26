# Retro 100-142: cj02_w3g2_orch share (107 124 126 130 140)

No new bench was run. Every number below comes from a committed ledger, plan doc or fix.archive file (shas cited).
Partition: README.md@e6ce5d41 (cj05).

| plan | Goal claimed | measured evidence | verdict | code still live (file:flag, default) | keep/remove/fix | repos |
|------|--------------|-------------------|---------|--------------------------------------|-----------------|-------|
| 107 prg ask sql audit | 6/6 DONE: lint, `__num` recipe rewrite, schema cap on CREATE TABLE boundary, SKILL.md rules in the planner (NRULES) | F.1 frozen replay c23ba216: gold 246->246, hold 239->239, 0 flips; num_rewrite fired on 8 rows and changed no verdict (askbench-eval 94f1dd1ca, fix.archive/107.F.replay.md). F.3 live gold.p107.r1 246/250 is +21/-0 vs p81.r2, but other changes landed in the same window, so it is not 107 alone. Hold live never ran (quota; user ruled the replay enough). | neutral (correctness guard; 0 numeric sites hit a `__num` twin on gold) | prg-ask.sh: `PRG_ASK_NUM_REWRITE` (1), `PRG_ASK_TWIN_REWRITE` (1), `PRG_ASK_SCHEMA_CAP` (150000 B, schema-cut.awk), `PRG_ASK_NUM_PROBE` (1); `--lint-sql` + jq/sql-lint.jq, jq/num-rewrite.jq; NRULES in the planner prompt | keep the schema cap and NRULES (they prevent prompt overflow and drift). The NUM/TWIN rewrite has a 0-hit record: hand to 141 F to measure or remove. Fix the pre-existing red tests listed in 107 Z.2 (budget-loop U4.trunc, cut K4, keyword-budget T2, plan-shape T2/T3, unsample, schema E.strict x3, join-skip T4 flaky). | cluster, bin2md (e07fcd0 two-col form gap), ssg_agent 0905fb3 |
| 124 af03 grader/ask/ctxcore | 4/4 DONE: grader fixes (rule03 RANK.EQ/any-of/optional header/dedupe/quarantine), ask-shape task-type classify, final-artifact readback, P legs | Z: c3 onx 37/41 and c3r2 38/41 vs offp 34/41, lost 0 (EAEval ec92c549, askbench-eval aa430763d). Before the grader fix: c2 onx 22/34. A.3 ablation (060dbe47, 77dee076): no delta from the ask-shape change alone. | kept win (most of it is the grader fix; ask-shape is neutral on its own) | EAEval src/rule03.py; prg ask-shape.js task-type classify (always on); OA final-artifact.js mainApply readback ok/miss-loud/lost (always on); test af03-out-spec 111/0 | keep. The grader is now folded into the 130 CER / AL unified grader. | EAEval, cluster, OA, askbench-eval |
| 126 h3b/af03/h19 -> h105 (lead cj01; cj02 contributor) | Goal 3/6: G1/G2/G3 [X]; G0 UNIFY, G4 climb onx c126 > offp, G5 [ ] | b0 on one model-free grader: r1 offp 65 / onx 69, r2 63 / 74 of 99, lost 4 / 3 (EAEval c70da34284, d8491b02). c126g onx r1 = r2 = 72/99 (fix.archive/EVN.compare.askbench.run.oct.26.md, grade 6fb0b2ed4e). Phase F (c126 x2 vs offp b0) was never flipped and Z never ran. | grader unification: kept win. Climb (E1-E5): never measured against its gate. 72 vs b0 onx 69/74 is flat. | prg-ask.sh `PRG_ASK_KW_LABELS` (1, E4a label scoring); ask-shape kinds valuation/cashflow/actual_vs/scenario/... (E1/E4b/E5a); OA ctxcore-officejs.js E5 writer TASK_KIND/TASK_APPEND (PIN_OA ec0a9fe); tests ask-built-126e1, ask-spec-126e4b, ask-write-126e5{,b,b-cj05} | fix: close 126 F/Z (or ABORT them, citing c126g 72/99). Each E kind needs a per-case delta before 143 builds on it. Do not add more kinds. | cluster, OA, AL, EAEval, CD |
| 130 CER calc engine recalibration | 5/5: one model-free grader; h105 = 99 in CD; grader in AL | HOLD agreement 0.6867 vs gate 0.85; grid ceiling 0.691; user accepted ~.70 (EAEval 866587b553). CD c1a8470637 (PIN_DS c1a8470). AL 44f3547bb: 0/198 DIFF on r1+r2 (EAEval 6eff848f2d). Phase P HALT 3/4; P.3 was delivered via EAEval plan 04 (src/cer, 19 tests pass). | kept win (one reproducible grader), with agreement below the original target | EAEval bin/cer + knobs.json (pass_at .9, num_share .75, disc off); hc3b_cer.py shim; cihc-grader in AL; 7 cases LISTED for T5 | keep. Remove the hc3b_cer.py shim once nothing imports it (to 141 F). The Excel-COM-only dependency stays documented. | EAEval, CD, AL, cluster |
| 140 parallel batch SQL (cj02 = Phase A) | Goal 0/1; B/C/Z ABORT (frozen by 142 T2) | A (EAEval dc74676594, report/w7.140.tail.md, 655 traces / 458 asks): SQL exec <= 0.012 s per ask, so parallel saves ~0. The real tail is the precise-fallback cut on wide tables: 188/458 asks, +19 s, pass 74.6% vs 82.5%. The w7z3 audit (ba57339b) found batch saved 0 turns. | negative (the idea); the A diagnosis was useful | prg-ask.sh `PRG_ASK_SQL_BATCH` (0; plus lane file $CTXCORE_POINTER.sqlbatch), `PRG_ASK_SQL_BATCH_COLS`, `PRG_ASK_SQL_BATCH_JOBS` (0f7f2259, 4bfdf268); bin2md `--query-loop --jobs` 94c278e (in PIN_B2M 4bbfac7) | remove the SQL_BATCH path and the lane file hook (to 141 F). bin2md --query-loop can stay if another caller uses it, otherwise drop --jobs. Open lever: the precise-fallback cut on wide tables. | cluster, bin2md, EAEval |

## Flags handed to 141 Phase F (cj03)

- `PRG_ASK_SQL_BATCH` / `_COLS` / `_JOBS` and the `$CTXCORE_POINTER.sqlbatch` lane hook (prg-ask.sh:438, 1889, 2674-2698): default 0, saved 0 turns (ba57339b). **remove**.
- bin2md `--jobs` (94c278e): only 140 C used it. **remove** unless 141 F finds another caller.
- `PRG_ASK_NUM_REWRITE` / `PRG_ASK_TWIN_REWRITE` (prg-ask.sh:928, 946; default 1): fired on 8 rows with 0 verdict change (107 F.1). **Measure on hold or remove.**
- `PRG_ASK_KW_LABELS` (prg-ask.sh:624; default 1): 126 E4a, with no isolated measurement. **Keep**, pending the 126 F close-out.
- EAEval `hc3b_cer.py` shim (130): **remove** after its importers move to src/cer.

## What worked / what cost too much / never again

- Worked: fix the grader before climbing (124: 22/34 -> 37/41 came mostly from rule03; 130: one model-free grader with 0/198 DIFF in AL). Phase A of 140 measured the stage first and killed the lever cheaply.
- Cost too much: the CER agreement chase toward .85 when the grid ceiling was .69. Also, 126 E1-E5 shipped about 10 commits and 3 repos of ask kinds and writers while F (the c126 measurement) never gated them.
- Never again: an orch lapse with no backup takeover (107, ~12 h). Task text that names the wrong env var (hold.p107.r1.wrongsrc: EVAL_SRC vs GOLD_SET). A plan whose lever (parallel SQL) targets a stage nobody had timed.

## Re-check 2026-10-31T21:5xZ (cj02_w3g2_orch, 0 model calls, tests at cluster HEAD)

- 107 Z.2 reds: most are green now.  ask-budget-loop 8/0, ask-cut 6/6, ask-unsample PASS, ask-schema 69/0 and
  ask-join-skip PASS.  Still red: **ask-keyword-budget T3.untouched** (10/1) and **ask-plan-shape T2.bytes** (16/1).
  These two are the only items for 141 F to fix or re-baseline before R.3, so that the prg suite is all green.
- My plans' own tests are green: ask-sql-rules 63/0, ask-sql-lint 19/0, af03-out-spec 102/0, ask-built-126e1 23/0,
  ask-sql-shape-126e3 9/0, ask-spec-126e4b 15/0, ask-write-126e5 20/0, ask-hc3b-123 70/0, ask-sql-batch-140c 5/0,
  ask-agg-tail-141d 9/0.
- 126 F did run (EAEval report/h105.c126.md): c126 onx 72/72 vs b0 offp 65/63.  The `check --tag c126 --base b0`
  verdict is **G4 FAIL**: 4 lost per run (gate <= 1), and hc3b r2 is 25 < 26.  The stable losses are analyze-data_13 and
  finbench_184; the other 5 lost cases flip between runs.  The owner can close F with this measured FAIL (not "never measured").
- 130: EAEval main moved src/cer past HC3B_PIN 866587b553, so the pin guard refuses on main.  c126 had to grade in a
  worktree with a py3.12 venv.  R.3 fix: re-pin HC3B_PIN to main, or retire the guard together with the shim.
- 140 path in the bench: Z7 ran with lane `corpus.on.sqlbatch=1`.  The 141 F removal must also drop that lane file
  from the bench setup.
- R.3 alignment: ssg_agent's prg mirror is behind cluster (it misses jq/agg-sql.jq, 141 D.5, cluster 28a975c4).
