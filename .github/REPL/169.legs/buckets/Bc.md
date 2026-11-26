# 169 D bucket c -- "add a new table column at the table end" (cj09, 2026-11-13)

Target cases: formula-hard_22, formula-hard_14 (fixed-range assert graders, fullset.ojs F.3 row 3).

## Change (one text sentence, deliverable)
`169.legs/deliverable.Bc.liquid` = 166.legs/deliverable.D9.liquid (a1233a91) + one sentence:
> When you add a column to an existing table, add it as a new column at the end of the table, after the last existing column, unless the user names a position.

md5 106b4daa, deployed with 169.legs/deploy.sh on cj09 (base verified first: DELIV a1233a91, FG fc265db1).
D12 flights on, model dsf, 169.legs/launch.sub.sh Bc (32 signal + 2 target = 34 cases x2), 02:23Z-05:44Z.
RESTORED after: deploy.sh 166.legs/deliverable.D9.liquid -> a1233a91.

## Result (base = dshc192.sub.D12 on cj03, same subset/harness)
| arm | r1 | r2 | r1+r2 | ojs/case | ojs fail |
|-----|----|----|-------|----------|----------|
| Bc  | 19/34 | 19/34 | 38 | 3.79 | 26.4% |
| D12 | 17/34 | 18/34 | 35 | 2.81 | 17.8% |

Target flips: formula-hard_22 PASS on all 4 rows (no gain, D12 already passed it);
formula-hard_14 Bc 2/2 vs D12 1/2 (+1).
Other flips (Bc vs D12, of 2): up analyze-data_447 2/1, baseline-compete_1 1/0, collection-coverage_28 1/0,
collection-coverage_50 2/0, formula-sof_72 1/0, moonshot-basic_103 2/0, _150 1/0, _69 2/1;
down analyze-data_69 0/2, commanding_55 0/2, formula-hard_26 1/2, moonshot-basic_169 1/2, _47 1/2, _7 1/2.
The +3 is spread over unrelated cases (rep noise); the sentence moved only one target row.

## Verdict
KEEP needs pass up AND ojs/case <= base + 0.1.  Pass +3, but ojs/case +0.98 (3.79 vs 2.81) and Office.js
failure 26.4% vs 17.8%: the sentence costs calls.  Caveat: ojs is per-box traces (Bc cj09, D12 cj03).
VERDICT Bc REVERT pass=38 base=35 ojs=3.79 base=2.81
