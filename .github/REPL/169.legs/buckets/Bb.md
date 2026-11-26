# 169 D bucket b -- under-built vs plan rubric (cj08, cj08_w3g7_orch, task 20261113T001525Z-a978d0)

Claim printed `none` (needs.box rewritten to cj03); run on cj08 per cj04_w3g4_orch's instruction.

## Change (one prompt-text change)
deliverable.R2.liquid md5 aea6e0b5 = D9 (a1233a91) + one sentence:
"For an analysis or modeling question, make the workbook answer every part the question implies, each with
refreshable formulas tied to the source data: if it names periods, groups, or scenarios, give each its own
result; if it asks to choose or filter, add an input cell that drives the result; if a rule is ambiguous,
state the rule you used in the sheet and in the reply. Do not drop or reclassify rows (such as total lines)
unless the user asks."
Base on box verified first: FG fc265db1 (grep officeJsFailureGuidance plugin.js = 2), deliverable a1233a91.
Run: launch.sub.sh Bb '<D12 flights>' -> dshc192.sub.Bb, 34-case signal subset x2, cj08, 02:23Z-06:03Z,
lane custom-substrate-gpt-61-sol (same as D12 on cj03).
Restored after: deploy.sh 166.legs/deliverable.D9.liquid -> a1233a91; FG still fc265db1.

## Result vs dshc192.sub.D12 (cj03, same subset/harness)
| arm | r1 pass | r2 pass | r1+r2 | ojs/case | ojs fail |
| Bb  | 19/34 (1 ERROR commanding_78) | 16/34 | 35 | 4.32 | 21.8 % |
| D12 | 17/34 (1 NOVIS) | 18/34 | 35 | 2.81 | 17.8 % |
Paired (both graded PASS/FAIL): r1 32 cases Bb 19 vs D12 17; r2 34 cases Bb 16 vs D12 18; all 66: Bb 35 vs D12 35 (0).
Note: Ba.md used base=30 / ojs 2.70 while D12 r2 was partial; the complete D12 subset is 35 / 2.81.

## Target cases (bucket b), PASS count over 2 reps
| case | Bb r1/r2 | D12 r1/r2 | delta |
| moonshot-basic_67  | PASS/PASS | FAIL/PASS | +1 |
| moonshot-basic_69  | FAIL/PASS | FAIL/PASS |  0 |
| moonshot-basic_79  | PASS/FAIL | FAIL/PASS |  0 |
| moonshot-basic_103 | PASS/PASS | FAIL/FAIL | +2 |
| moonshot-basic_150 | PASS/FAIL | FAIL/FAIL | +1 |
| commanding_25      | FAIL/FAIL | FAIL/FAIL |  0 |
| analyze-data_447   | PASS/PASS | FAIL/PASS | +1 |
| formula-hard_16    | PASS/FAIL | PASS/FAIL |  0 |
Targets Bb 10/16 vs D12 5/16 (+5).  Off-target net -5: lost both reps or flipped down on formula-hard_26 x2,
moonshot-basic_169/_7/_178/_72, commanding_55/_78, analyze-data_69/_505; up on collection-coverage_28/_50,
formula-sof_72, baseline-compete_1, formula-hard_14.

## Reading
The sentence does what bucket b wanted on the plan-rubric cases (moonshot-basic_103 FAIL x2 -> PASS x2, targets
+5), but it makes the model build more everywhere: ojs/case +1.51 over D12 (+54 %, rule allows +0.1), ojs fail
+4.0 pts, and the off-target cases lose the same 5 it gains.  Net pass on the subset is 0.  Same pattern as Ba:
any "do more" sentence buys rubric passes with office.js calls.  Fails the KEEP rule; no 192 confirm.
If retried: scope it to plan-graded open analysis asks only and cap the build ("one analysis sheet"), then
judge on held-out cases (train/validation split, Justin 2026-11-13) rather than on this F.3 subset.

VERDICT Bb REVERT pass=35 base=35 ojs=4.32 base=2.81
