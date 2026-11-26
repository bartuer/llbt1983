# S5 + S6 ask-value review (plan 109 C pilot n=5 -> Z.2: S5 n=22, S6 n=15; one run per arm)

Question: does ask (onx: ctxcore ASK -> SQL -> OfficeJS WRITE) help the Excel Agent find the correct
final answer more efficiently than offp (agent alone)?

## Graders (all arm-neutral, hidden sheets ignored)
- REF  = CD agentic rubric, gpt-6.1-sol (Substrate), 3 votes, PASS >= 0.8  (h30.case/109/S5.ref.tsv)
- AF   = answer-first gold.af.json (af-gold.py; values computed from the INPUT files the agents saw),
         grade.py af mode: recall >= 0.9 of asked values in VISIBLE new/changed cells (0.5% rel, x100, sign-free)
         AND format items the query names (sheet name, header tokens, live formulas)
- OLD  = lane-J SQL join-row gold (biased toward onx: it rewards the dump the ask produces)

| case | arm  | OLD  | REF (score) | AF (recall, fmt)        | in tok | out tok | wall s | asks | answer provenance |
|------|------|------|-------------|--------------------------|-------:|--------:|-------:|-----:|-------------------|
| cd16 | offp | FAIL | PASS 1.0    | PASS 1.0                 | 130k | 4.3k |  78 | 0 | agent formulas |
| cd16 | onx  | PASS | PASS 1.0    | PASS 1.0                 | 303k | 4.6k | 124 | 2 | ASK dump + agent formulas |
| cd10 | offp | FAIL | FAIL .591   | FAIL .88                 | 100k | 4.4k | 111 | 0 | agent formulas, app count off |
| cd10 | onx  | PASS | FAIL .727   | PASS 1.0                 | 246k | 3.3k | 144 | 2 | ASK SQL distinct count (correct) |
| cd03 | offp | FAIL | FAIL .286   | FAIL .75                 | 269k | 4.7k | 115 | 0 | agent formulas, partial ranking |
| cd03 | onx  | PASS | FAIL 0.0    | FAIL .013 (no formulas)  | 180k | 0.8k |  93 | 2 | ASK dump only; agent says "ranking not completed" |
| cd23 | offp | PASS | PASS .923   | PASS 1.0                 | 168k | 6.6k | 134 | 0 | agent SUMIFS heatmap |
| cd23 | onx  | PASS | FAIL 0.0    | FAIL .088 (no formulas)  | 178k | 2.0k | 146 | 2 | ASK wrote source block; formula rewrite did not land |
| mc23 | offp | FAIL | PASS 1.0    | PASS 1.0                 | 259k | 4.3k |  79 | 0 | agent sheet |
| mc23 | onx  | PASS | PASS 1.0    | PASS 1.0                 | 500k | 5.2k | 113 | 2 | ASK SQL, signed delta |

Totals: OLD offp 1/5 onx 5/5 | REF offp 3/5 onx 2/5 | AF offp 3/5 onx 3/5.
AF vs REF agreement 9/10 (S5.agree.tsv).  Only disagreement: cd10 onx -- CD's own reference app counts
come from COUNTIFS(Application_Departments!C, dept, Applications!Q, "Active") (misaligned ranges ->
PMO 6/IT 5/HR 2/Legal 1); the true distinct counts are 12/13/9/4, which onx produced.  AF scores the
correct answer; the rubric anchors the buggy one.  Perturbation check: onx values x1.1 -> FAIL; answer
sheet removed (dump kept) -> FAIL.

Cost: onx used +52% input tokens (1.41M vs 0.93M over 5 cases) and +20% wall time (619s vs 516s).
Every onx run made exactly 2 ask-path calls (ASK, then WRITE/apply).

## Pilot reading (n=5; superseded by the Z.2 Conclusion at the end)
1. The "onx all correct, offp all wrong" result was gold bias: OLD rewards the SQL join dump the ask
   produces.  With an arm-neutral grader the arms tie on correctness (AF 3-3; REF 3-2 offp).
2. Ask did NOT make finding the answer more efficient: it cost more tokens and time on 4/5 cases.
3. Where ask helps: set/count questions that SQL answers directly (cd10 distinct apps, mc23 out-of-range
   list) -- there it got the exact answer even where CD's own rubric is wrong.
4. Where ask hurts: multi-step modelling with live formulas and tiers (cd03 ranking, cd23 heatmap).
   The ASK step returns a data block, the agent treats the write as done, and the asked model (formulas,
   tiers, matrices) never reaches the visible sheet.  Both onx failures are "dump, then stop".
5. Next lever (not ask itself): after WRITE, require the agent to build the asked layout with live formulas
   over the dump, or skip ASK when the query is a calculation model rather than a lookup/join.

## The A=(V,L,F,P) model -- where ask helps and where it hurts (plan 109 E; E.1 labels from query text only)

An asked artifact is A = (V values, L layout, F live-formula DAG, P presentation: CF/format/chart).
A query asks for some subset of {V, L, F, P}; a grader (AF format items, REF rubric) checks the same subset.
ASK can only ever deliver a part of V.  Hence, per route:
- ASK row (QA answer set): A = V only.  If V's relational core is hard (cross-file, anti-join, m:n DISTINCT),
  SQL is the shortest correct path to it -> answer mode (the SQL result IS the answer, placed visibly).
- DIRECT row (one workbook, build): A = V + F (+ L, P).  V via SQL is dead, so F still has to be built and V
  comes free with F.  ASK's value is only the READ (below); the answer is the agent's formula build.
- MIXED row: A = V + F where one V component (the m:n DISTINCT) is hard for formulas -> SQL stages it, the
  agent still builds F/L/P around it.
- SQL is relational algebra (select, project, join, group-by, set difference).  Its output is a bag of tuples:
  dead V in one 1-D block.  It has no F (no live cell dependencies), no L (no 2-D matrix or placed blocks)
  and no P (no CF, charts or number formats).  It also cannot express RANK-to-tier over a computed column
  in the workbook, a data table / what-if, CORREL over derived columns, or "same structure as Query 1".
- A spreadsheet is a functional DAG over cells.  Inside one workbook, every "join between tabs" is already a
  formula: SUMIFS/COUNTIFS/AVERAGEIFS = group-by aggregate, XLOOKUP/INDEX-MATCH = 1:1 join.  The agent
  writes these directly with Office.js, and they ARE the F the query asks for.
- So ask can shorten only the RELATIONAL CORE of V.  It pays off only when that core is hard for formulas:
  - a cross-file or non-xlsx source (pdf invoice, csv/tsv manifest);
  - an m:n bridge DISTINCT (cd10);
  - an anti-join / set difference ("not shipped", "ZIP with no practices");
  - a key match needing normalisation.
- The "we think it needs a join, but it does not" trap: cd16/cd18/cd19/cd23 all say "using tabs A, B, C".
  That is a multi-table phrase, but the tables sit in ONE workbook and the query names SUMIF/SUMIFS/IFERROR.
  The join is a criteria argument of a formula, not a SQL step.

Taxonomy over all 22 S5 queries (askbench-eval h30.case/109/S5.shape.tsv):

| route  | n  | rule (decidable before SQL)                                                   | cases |
|--------|---:|--------------------------------------------------------------------------------|-------|
| DIRECT | 15 | 1 workbook + artifact build + Excel fns / live formulas / matrix / rank-tier / CF / chart / model | cd03 04 05 06 12 13 16 17 18 19 21 23 24 25 27 |
| MIXED  |  1 | 1 workbook artifact, but the core is an m:n DISTINCT                            | cd10 |
| ASK    |  6 | QA answer set; >1 file or pdf/csv, or an anti-join / cross-source key match     | cd39 mc06 mc23 mc33 mc36 mc37 |

Pilot evidence by route (AF verdicts, input tokens onx/offp; n=5, one run each, a draw):

| route  | case | offp | onx  | tok onx/offp | reading |
|--------|------|------|------|-------------:|---------|
| DIRECT | cd03 | FAIL | FAIL | 0.67 | onx dumped source and stopped (no ranking/tiers) |
| DIRECT | cd23 | PASS | FAIL | 1.06 | onx dumped source; SUMIFS matrix + CF never landed |
| DIRECT | cd16 | PASS | PASS | 2.33 | same answer, onx paid 2.3x for a SUMIF table |
| MIXED  | cd10 | FAIL | PASS | 2.46 | SQL DISTINCT over the m:n bridge got 12/13/9/4 right |
| ASK    | mc23 | PASS | PASS | 1.93 | cross-file join; tie (offp also solved it) |

Reading: on DIRECT, ask never helped (0 wins, 1 loss, 1 tie at 2.3x cost).  The only win is the MIXED
m:n-distinct case.  This matches H1 so far.  E.2 confirms it on 22 after Phase D.

Solution as designed (plan 109 E.3, gated by E.4 = option 2, 2026-10-19e; revised 2026-10-19b/c):
- Do NOT skip ASK on DIRECT rows.  The hidden ctxcore sheet is the agent's READ of the workbook: onx replaces
  offp's opening Office.js reads with prg-ask + WRITE (cd03 onx: 0 excel calls).  Skipping ASK removes the read.
- Instead the route sets ASK's output mode, via a new OPTIONAL intent slot `mode`:
  - answer (ASK rows): the SQL result is the answer, as today;
  - read (DIRECT, MIXED): the dump is staging; ASK prints source refs (sheet!range, criteria columns) and a
    build checklist; a visible formula build over the SOURCE sheets is mandatory.
- A post-WRITE self-check: every asked item is in a visible cell, with formulas where F is asked.
  This closes "dump, then stop" (the failure is the missing build after the read, not the read).
- Stability first: additive only, behind CTXCORE_ASK_MODE (default answer = byte-identical to today), one change at
  a time, regression check on ASK cases before any bench, rollback = unset the switch.

## Read-substitution evidence (E.3b, pilot traces h30r2 r1)

ASK is not only a join engine: in onx it IS the agent's read of the workbook.  Tool calls per arm
(excel = excel_interact_document; bash = prg-ask / WRITE / greps):

| case | offp    | onx               | reading |
|------|---------|-------------------|---------|
| cd16 | 3 excel | 3 bash + 3 excel  | read replaced, build done (PASS/PASS) |
| cd10 | 2 excel | 4 bash + 2 excel  | read replaced, build done |
| cd03 | 4 excel | 2 bash + 0 excel  | ASK, WRITE, stop: read done, build never started |
| cd23 | 5 excel | 5 bash + 1 excel  | ASK, WRITE, 3 skill greps, 1 read, stop |
| mc23 | 3 excel | 4 bash + 2 excel  | read replaced, build done |

offp opens with 1-2 Office.js read programs (sheet list, getRange values), then writes.  onx replaces those
reads with prg-ask + WRITE (the hidden ctxcore sheet).  Removing ASK on DIRECT rows would remove the read, not
save it (user 2026-10-19b).  The failure is the missing BUILD after the read -> read mode, not "skip ASK".

## Mode design as implemented (E.5, behind CTXCORE_ASK_MODE, default answer)

- Rule, one place: `prg/jq/ask-mode.jq` -- Q + source file list -> {route ASK|MIXED|DIRECT, mode answer|read}, no model,
  before any SQL.  ASK = >1 file or a non-workbook source, or no build verb; MIXED = 1-workbook build whose core is an
  m:n unique/distinct over a bridge; DIRECT = any other 1-workbook build.  `cihc/ask-route.py` is the CLI over it.
- Switch: `CTXCORE_ASK_MODE` unset|answer = no new slot, byte-identical; `read` = force read; `auto` = the rule.  Lanes
  without env read `$CTXCORE_POINTER.askmode`.  Rollback = unset; no OA build needed.
- Additive intent slots: `slots.askmode` (the switch, H.3 r2) and `slots.mode="read"` (the route); prg-ask prints
  "mode read (...) -- the ctxcore sheet is staging; build the asked items as live formulas over the source sheets".
- Post-WRITE self-check (H.3 r2): `ctxcore-officejs --apply` with askmode on and only `ctxcore_work*` written returns
  incomplete/no_visible with next = build every asked item visibly, instead of "reply now".  Fired 12/22, 11 of those PASS.
- Gates (E.5): ask-mode.test.sh 8 PASS / 0 FAIL; mode vs S5.shape.tsv 22/22; check-embed.sh IN SYNC; switch unset on
  mc23/cd39 byte-identical to pre-E.5 prg-ask (after dropping timing/dir fields).

## Measured numbers (E.2 / E.3 / E.6; AF model-free, one run per arm -> a 1-case difference is a draw)

Source: h30.case/109/S5.e2.route.md (e2-route.py), S5.e2.tok.tsv, S5.e6.visible.tsv, S5.e3.route.tsv.
Arms: offp(h30r2), onx(h30r2), onx-auto(h109c2 = CTXCORE_ASK_MODE=auto + no_visible gate).

| route  | n  | AF PASS offp / onx / onx-auto | tok ratio onx / onx-auto | wall ratio onx / onx-auto | H1 |
|--------|---:|-------------------------------|--------------------------|---------------------------|----|
| DIRECT | 15 | 14 / 13 / 14 | 2.30x / 2.11x | 1.42x / 1.42x | held: never above offp, >= 2x tokens |
| MIXED  |  1 |  0 /  1 /  0 | 2.46x / 3.09x | 1.30x / 1.30x | undecided (n=1; a build is not sufficient) |
| ASK    |  6 |  4 /  3 /  4 | 1.22x / 2.84x | 1.49x / 1.87x | not held (onx -1); onx-auto ties only |
| ALL    | 22 | 18 / 17 / 18 | 2.05x / 2.24x | 1.42x / 1.45x | -- |

- E.6 DIRECT sample (cd03 cd16 cd23 cd04 cd05): onx-auto 4/5 = offp 4/5 (cd03 fails both).  Every onx-auto row of the
  22 has a visible build (200-3188 new formulas on the 5); 0 onx-auto "dump, then stop".  The only dump-stop rows left
  are offp mc33 and mc36.  Read mode closed the onx failure class (cd03/cd23 onx h30r2 -> build in h109c2).
- E.3 route check (S5.e3.route.tsv): 56 rows = 34 h30c queries + S5.shape.tsv 22; agree 56/56 (100% >= 90%).  The 22 S5
  rows are in-sample (rule written with the labels in view); the 12 S1/S3/S4 rows are out of sample: 9 ASK (multi-file
  or csv/docx, QA) and 3 DIRECT (p54 consulting/finbench/supply-chain single-workbook builds), 12/12.

Bottom line: read mode makes onx correct where offp is (DIRECT 14 = 14, no dump-stop), but it does not make it
cheaper (2.1x tokens, 1.4x wall).  Ask's measured value stays on hard relational cores (cd10 h30r2, mc23) and on
reading; on DIRECT it is cost, not accuracy.  n is small and every arm is one run: a draw, not a verdict.

## Z.2: all 22 S5 cases x 2 arms (h30r2, one run per arm)

Sources (askbench-eval): AF verdict + recall = h30.case/109/Z1.regrade34.tsv S5 rows (== h30r2 ledger .verdict, 44/44);
REF = h30.case/109/S5.ref.tsv (CD rubric, gpt-6.1-sol, PASS >= 0.8); in/out tok = S5.e2.tok.tsv (officeagent.log USAGE_SUMMARY);
wall s + calls = h30c.h30r2.{offp,onx}.r1/shard.*/ledger.jsonl .wall_s/.calls; route = S5.shape.tsv;
onx-auto = h30.case/S5.climb.tsv column h109c2 (CTXCORE_ASK_MODE=auto + no_visible gate, E.6).

| case | route | arm | AF (Z.1) | recall | REF (score) | in tok | out tok | wall s | calls | onx-auto h109c2 |
|------|-------|-----|----------|-------:|-------------|-------:|--------:|-------:|------:|-----------------|
| cd03 | DIRECT | offp | FAIL | 0.75 | FAIL 0.286 | 269k | 4.7k | 115 | 6 |  |
| cd03 | DIRECT | onx | FAIL | 0.562 | FAIL 0.0 | 180k | 0.8k | 93 | 6 | FAIL |
| cd04 | DIRECT | offp | PASS | 1.0 | PASS 1.0 | 364k | 5.9k | 139 | 7 |  |
| cd04 | DIRECT | onx | PASS | 1.0 | PASS 1.0 | 385k | 5.1k | 135 | 9 | PASS |
| cd05 | DIRECT | offp | PASS | 1.0 | PASS 0.952 | 70k | 3.2k | 66 | 4 |  |
| cd05 | DIRECT | onx | PASS | 1.0 | PASS 1.0 | 269k | 4.6k | 115 | 7 | PASS |
| cd06 | DIRECT | offp | PASS | 1.0 | PASS 1.0 | 138k | 3.8k | 87 | 4 |  |
| cd06 | DIRECT | onx | PASS | 1.0 | PASS 1.0 | 308k | 5.0k | 136 | 6 | PASS |
| cd12 | DIRECT | offp | PASS | 1.0 | PASS 0.87 | 147k | 3.3k | 99 | 4 |  |
| cd12 | DIRECT | onx | PASS | 1.0 | PASS 0.957 | 337k | 4.8k | 119 | 6 | PASS |
| cd13 | DIRECT | offp | PASS | 1.0 | PASS 1.0 | 156k | 3.5k | 98 | 5 |  |
| cd13 | DIRECT | onx | PASS | 1.0 | PASS 1.0 | 518k | 7.1k | 189 | 6 | PASS |
| cd16 | DIRECT | offp | PASS | 1.0 | PASS 1.0 | 130k | 4.3k | 78 | 5 |  |
| cd16 | DIRECT | onx | PASS | 1.0 | PASS 1.0 | 303k | 4.6k | 124 | 6 | PASS |
| cd17 | DIRECT | offp | PASS | 0.917 | PASS 1.0 | 47k | 1.0k | 46 | 4 |  |
| cd17 | DIRECT | onx | PASS | 0.917 | PASS 1.0 | 100k | 1.5k | 56 | 4 | PASS |
| cd18 | DIRECT | offp | PASS | 1.0 | PASS 1.0 | 74k | 3.0k | 60 | 4 |  |
| cd18 | DIRECT | onx | PASS | 1.0 | PASS 1.0 | 195k | 5.5k | 108 | 5 | PASS |
| cd19 | DIRECT | offp | PASS | 1.0 | PASS 1.0 | 115k | 4.8k | 83 | 5 |  |
| cd19 | DIRECT | onx | PASS | 1.0 | PASS 0.963 | 336k | 5.8k | 137 | 5 | PASS |
| cd21 | DIRECT | offp | PASS | 1.0 | PASS 1.0 | 69k | 2.9k | 62 | 4 |  |
| cd21 | DIRECT | onx | PASS | 1.0 | PASS 1.0 | 186k | 3.4k | 88 | 6 | PASS |
| cd23 | DIRECT | offp | PASS | 1.0 | PASS 0.923 | 168k | 6.6k | 134 | 7 |  |
| cd23 | DIRECT | onx | FAIL | 0.014 | FAIL 0.0 | 178k | 2.0k | 146 | 5 | PASS |
| cd24 | DIRECT | offp | PASS | 1.0 | PASS 1.0 | 184k | 6.2k | 98 | 6 |  |
| cd24 | DIRECT | onx | PASS | 1.0 | PASS 1.0 | 457k | 4.9k | 116 | 7 | PASS |
| cd25 | DIRECT | offp | PASS | 1.0 | PASS 1.0 | 189k | 5.6k | 117 | 8 |  |
| cd25 | DIRECT | onx | PASS | 1.0 | PASS 1.0 | 295k | 8.1k | 176 | 8 | PASS |
| cd27 | DIRECT | offp | PASS | 1.0 | PASS 1.0 | 466k | 5.5k | 99 | 8 |  |
| cd27 | DIRECT | onx | PASS | 1.0 | PASS 1.0 | 915k | 4.5k | 112 | 10 | PASS |
| cd10 | MIXED | offp | FAIL | 0.88 | FAIL 0.727 | 100k | 4.4k | 111 | 4 |  |
| cd10 | MIXED | onx | PASS | 1.0 | PASS 0.818 | 246k | 3.3k | 144 | 5 | FAIL |
| cd39 | ASK | offp | PASS | 1.0 | PASS 1.0 | 167k | 2.8k | 70 | 4 |  |
| cd39 | ASK | onx | PASS | 1.0 | PASS 1.0 | 179k | 0.6k | 78 | 3 | PASS |
| mc06 | ASK | offp | PASS | 1.0 | PASS 1.0 | 332k | 3.1k | 73 | 5 |  |
| mc06 | ASK | onx | FAIL | 0.0 | FAIL 0.0 | 414k | 1.6k | 147 | 10 | FAIL |
| mc23 | ASK | offp | PASS | 1.0 | PASS 1.0 | 259k | 4.2k | 78 | 5 |  |
| mc23 | ASK | onx | PASS | 1.0 | PASS 1.0 | 500k | 5.2k | 112 | 6 | PASS |
| mc33 | ASK | offp | FAIL | 0.0 | FAIL 0.0 | 71k | 0.8k | 45 | 3 |  |
| mc33 | ASK | onx | FAIL | 1.0 | FAIL 0.0 | 85k | 1.1k | 69 | 3 | FAIL |
| mc36 | ASK | offp | FAIL | 0.0 | FAIL 0.0 | 52k | 0.7k | 36 | 3 |  |
| mc36 | ASK | onx | FAIL | 0.0 | FAIL 0.0 | 87k | 0.7k | 63 | 2 | PASS |
| mc37 | ASK | offp | PASS | 0.967 | PASS 1.0 | 134k | 3.8k | 79 | 4 |  |
| mc37 | ASK | onx | PASS | 1.0 | PASS 0.81 | 89k | 0.9k | 82 | 3 | PASS |

Totals (n=22 per arm):

| arm  | AF PASS | REF PASS | in tok (sum) | wall s (sum) | tool calls (sum / median) |
|------|--------:|---------:|-------------:|-------------:|--------------------------:|
| offp | 18/22 | 18/22 | 3.70M | 1874 | 109 / 4.5 |
| onx  | 17/22 | 17/22 | 6.56M (1.77x; median per-case 2.05x) | 2546 (1.36x; median 1.42x) | 128 / 6 |
| onx-auto (h109c2) | 18/22 | -- | median per-case 2.24x | median 1.45x | -- |

- AF vs REF: 44/44 rows agree (Z.1).  The pilot's only disagreement (cd10 onx, buggy CD COUNTIFS reference) is
  gone: S5.ref.tsv now carries REF PASS 0.818 for it, matching AF PASS.
- Per-case verdict differences offp vs onx (h30r2): 3 of 22.  onx wins cd10 (MIXED, m:n DISTINCT); onx loses cd23
  (DIRECT, dump-then-stop) and mc06 (ASK, recall 0).  19/22 identical.  Net -1 = a draw at one run per arm.
- onx-auto (read mode) flips cd23 back to PASS and mc36 to PASS, but loses cd10 (MIXED) and still fails mc06: 18 = offp 18.
- Cost: onx was cheaper on input tokens in 2/22 (cd03 = a dump-stop failure, mc37) and faster in 2/22 (cd03, cd04).
  On the other 20 it paid more.  onx made more tool calls (the ASK + WRITE bash steps come on top of Office.js).
- mc33 onx: recall 1.0 but AF FAIL -- the values are present but a non-recall AF item fails (answer-first: both gate PASS).

## Z.2: S6 (plan 109 W.2, AF-graded, onx = CTXCORE_ASK_MODE=auto)

Source: askbench-eval h30.case/109/S6.w2.{md,tsv} (run h30c.h109w2.{offp,onx}.r1, AL grader 2787a2f), S6.join.tsv, S6.route.tsv.
4 cases (bt04 bt09 j05 j10) are infra RETRY on c04 in both arms (pane never connected; the h109w2b rerun aborted)
and are excluded, so n is per direction below.  Token counts are not in the S6 ledgers (tok null; no traces kept),
so S6 efficiency is wall and tool calls only.

| direction | n valid | offp PASS | onx PASS | onx - offp | wall s sum offp / onx | calls sum offp / onx |
|-----------|--------:|----------:|---------:|-----------:|-----------------------|----------------------|
| join (j01-j10)       | 8 | 8 | 4 | -4 | 636 / 640  | 37 / 50 |
| bigtable (bt01-bt09) | 7 | 7 | 6 | -1 | 738 / 1047 (1.42x) | 51 / 58 |

- join: every S6 join case is a SEMANTIC key match (S6.join.tsv: exact join hits 0-3 of 7-48 left rows; normalised key
  hits all; exact_vs_sem = DIFF on 10/10).  ASK routes all 10 (S6.route.tsv).  onx FAILs: j01 wrong row (recall 0.125),
  j03 recall 0.833 < 0.9, j04 refused ("couldn't verify", recall 0), j09 wrong key mapping (recall 0.333).  offp solved
  all 8 with 4-6 Office.js calls.  Even if onx won both RETRY cases it would be at most 6 vs 8.  -4 at n=8 is beyond the
  one-run draw band: a real onx regression on semantic joins.
- bigtable: -1 at n=7 is a draw (bt03 onx FAIL with recall 1.0 = non-recall AF criteria).  onx was slower on 6/7 (+30-120 s).

## Conclusion (Z.2; answers G4)

G4: does ask (prg-ask/SQL + the ctxcore_work dump) REALLY help onx reach the correct final answer, and efficiently?
Evidence base: S5 n=22 (44 arm rows, AF = REF 44/44) and S6 n=15 valid (join 8, bigtable 7).  Every arm is ONE run,
so a 1-case difference is a draw; only differences well outside that band are read as real.

1. Correctness -- NO, ask does not make onx more correct.
   - S5: onx 17/22 vs offp 18/22 (h30r2); with read mode (onx-auto h109c2) 18 vs 18.  19/22 cases identical.  A draw.
   - S6: onx 10/15 vs offp 15/15; join 4/8 vs 8/8 (real loss), bigtable 6/7 vs 7/7 (draw).
   - Over all 37 valid cases onx is never ahead overall; the only case where ask turns FAIL into PASS is cd10 (S5 MIXED,
     m:n DISTINCT), and that win did not reproduce under onx-auto (h109c2 FAIL).
2. Efficiency -- NO.  S5 onx used 1.77x input tokens in total (median per case 2.05x; onx-auto 2.24x), 1.36x wall in total
   (median 1.42x), and more tool calls (128 vs 109).  It was cheaper on only 2/22 cases, one of them a failure.  S6: no
   token data; bigtable 1.42x wall, join same wall but +35% calls for half the PASSes.
3. Why, in the A=(V,L,F,P) model (E.7, kept above):
   - SQL can deliver only part of V, as a dead 1-D block.  On DIRECT rows (15/22 S5, 8/9 S6 bigtable) the asked artifact
     is V+F(+L,P); F has to be built by the agent anyway and V comes free with F.  Ask there is a costly READ
     (2.1-2.3x tokens), never a correctness gain (DIRECT 13-14 vs 14).  Its S5 failure class "dump, then stop"
     (cd03/cd23 h30r2) was closed by read mode (E.5), which brought onx-auto to parity, not above it.
   - ASK rows (QA answer sets, V only) are where SQL should pay.  S5 ASK: onx 3/6, onx-auto 4/6 vs offp 4/6 -- a tie
     at best.  S6 join: when the join key needs normalisation (case, punctuation, name order, zero-padding, phone
     format), exact SQL equality misses it, ask-routed reads miss the key, and onx loses 4 of 8 that offp's eyeball +
     Office.js read solves.  The one place ask is shortest is an m:n DISTINCT / clean-key relational core (cd10, mc23),
     n=2, and only one of those (cd10 h30r2) beats offp.
4. Answer to G4: on this evidence ask does NOT really help onx reach the correct final answer (S5 draw, S6 join loss),
   and it is not efficient (about 2x input tokens and 1.4x wall for equal or fewer PASSes).  Its value is confined to
   hard relational cores with clean keys (n=2 of 37), which is too small and too noisy (one run) to claim a win.
5. Levers if ask stays: (a) normalise keys before the SQL join (S6.join.tsv shows sem_n = left_n on 10/10) or fall back
   to the agent read when exact hits << left rows; (b) keep read mode + post-WRITE visible-build check (closed dump-stop);
   (c) route DIRECT builds to a cheap read, not a full ASK dump, to cut the 2x token cost.  Re-measure with >= 2 runs
   per arm before any claim beyond "draw".

### V: key normalisation (plan 109 V, ladder only, model-free, n=10)

Source: askbench-eval h30.case/109/S6.keyladder.tsv (cihc/af-keyladder.py, gold key pairs j01-j10).  Left keys matched,
cumulative rungs: r0 exact == exact_n 10/10.  r1 idcanon (today's bin2md `__key`) reaches sem_n on 0/10 (j01 1/14,
j06 7/18).  r2 casefold + strip non-alnum + strip leading zeros reaches it on 7/10 (j01 j02 j04 j06 j08 j09 j10), r3
token-sort adds j05 j07 (9/10), and j03 is an ALIAS map (r2 9/15, 13 alias pairs) that no rung fixes.  So lever 5(a)
is a wider key ladder (r2 + r3), not "run clean-spec".  Big tables need no index work (bt09 285613-row GROUP BY 0.087 s).
V.2 (re-bench onx with r2 keys) was NOT run: the deployed prg pin has no clean-spec, and r2 needs a new bin2md twin kind
(desire 421312).  So there is no S6.v2.tsv and no claim that normalised keys win back the 4 join FAILs; re-open V.2
when that twin lands.
