# 169 D bucket d -- per-case misses (cj06, 2026-11-13)

Task 20261113T001440Z-09b014 (wave).  Base verified on cj06 before the change: FG fc265db1, deliverable a1233a91.

## Trace read (D12 full-192, r1 fail traces vs cd_grader check)

| case | grader check | what D12 did | cause |
|---|---|---|---|
| moonshot-basic_138 | VLLM "bottom heavy" | answered "Top heavy" (mgr span 4.5 vs a 6:1 benchmark it invented) | judgement / wrong conclusion (gold reads the level pyramid); not prompt-fixable by one sentence |
| moonshot-basic_169 | VLLM "drop down for patient name" | built lookup view; list dataValidation failed ('invalid argument') 3x inside try/catch, final says "dropdown could not be attached" | named feature put in a guarded optional block, dropped |
| collection-coverage_28 | ojs: 2 series, Frequency smooth + markers, 2 axis groups | r1: lineMarkers, freq.smooth set, amp secondary set in the same sync, but chart left with one axis group (secondary not applied); r2: 8 calls fighting valueAxisSecondary (does not exist), series names lost (Series1/2) | named chart options (smooth, markers, 2nd axis) done as optional formatting; secondary axis API confusion |
| commanding_55 | ojs: ProfitMargin column values + PT data hierarchy ProfitMargin | r1: column ok; PT field NOT added, wrote formulas in F1:F6 beside the PT instead | named PivotTable field replaced with a look-alike |
| moonshot-basic_7 | ojs: Day/Month/Year cols, CF rule on Day, all cells white fill | r1: deleted + rebuilt Table481112, CF cellValue fill on Day -> grader also demands every body cell white -> CF fill evaluated as non-white (grader conflict); r2 passed | grader quirk + rebuild; noise |

Shared cause (3 of 5: _169, _28, _55): a feature the user NAMED was treated as optional formatting (try/catch skip, or a look-alike).
_138 is a judgement miss, _7 is a grader quirk / noise (D12 passes it 2/2 on the subset).

## Change (one prompt-text sentence, deliverable)

169.legs/deliverable.Rd.liquid = 166.legs/deliverable.D9.liquid + one paragraph (md5 a350d8ce):

> Anything the user names by feature (a PivotTable field, a dropdown list, a chart option such as smooth lines, markers or a second axis, a conditional format) is the task itself, not optional formatting: never leave it to a step that may be skipped, and never replace it with a look-alike such as formulas beside a PivotTable or a cell the user must type into. If the step for it fails, fix that step and run it again; if it still cannot be done, say so in one line.

Run: `169.legs/launch.sub.sh Bd '<D12 flights>'` on cj06, tag dshc192.sub.Bd, 34 cases x2.
Restored after: deploy.sh 166.legs/deliverable.D9.liquid -> a1233a913dbc4d60414917abf3526938.

## Result (subset 34 x2)

| arm | r1 | r2 | sum | ojs/case | ojs fail |
|---|---|---|---|---|---|
| D12 (cj03) | 17 | 18 | 35 | 2.81 | 17.8% |
| Bd (cj06)  | 18 | 20 | 38 | 3.93 | 24.0% |

Target cases (verdict/calls):

| arm | mb_138 | mb_169 | mb_7 | cc_28 | cmd_55 |
|---|---|---|---|---|---|
| D12 r1 | N/4 | P/10 | P/4 | F/4 | P/4 |
| D12 r2 | F/3 | P/6 | P/7 | F/4 | P/7 |
| Bd r1  | F/4 | P/7 | F/8 | F/5 | P/8 |
| Bd r2  | F/6 | P/12 | P/3 | P/5 | P/6 |

Targets 6/10 both arms (cc_28 flips once to P, mb_7 flips once to F): no target signal.  Pass +3 overall is
within the subset's run-to-run noise (D12 itself 17 vs 18), and ojs/case rises +1.12 (> 0.1 limit) with
fail rate 17.8% -> 24.0%: the "fix it and run again" clause buys retries.  Not a KEEP; not worse on pass, so NULL.

VERDICT Bd NULL pass=38 base=35 ojs=3.93 base=2.81
