# 169 D bucket a -- chat answer = literal ask (cj04, cj04_w3g4_orch, task 20261112T235349Z-eb40b1)

## Change (one prompt-text change)
deliverable.R1.liquid md5 42e067a0 = D9 (a1233a91) + one sentence:
"When the request asks to show, list, sort, filter, find, or summarize data, the final message must contain
the actual result values, not only a description of what you did: give the rows (or the top rows plus the
count) as a short table, and the key numbers in words."
Base on box verified first: FG fc265db1 (grep officeJsFailureGuidance plugin.js = 2), deliverable a1233a91.
Run: launch.sub.sh Ba '<D12 flights>' -> dshc192.sub.Ba, 34-case signal subset x2, cj04, 23:56Z-03:20Z.
Restored after: deploy.sh 166.legs/deliverable.D9.liquid -> a1233a91.

## Result vs dshc192.sub.D12 (cj03, same subset/harness)
| arm | r1 pass | r2 pass | r1+r2 | ojs/case | ojs fail |
| Ba  | 17/34   | 20/34   | 37    | 3.84     | 22.6 %   |
| D12 | 17/34 (1 NOVIS) | 13/28 (meta status=partial, 6 rows missing) | 30 | 2.70 | 17.1 % |
Paired (both graded PASS/FAIL): r1 33 cases Ba 16 vs D12 17; r2 28 cases Ba 16 vs D12 13; all 61: Ba 32 vs D12 30
(+2, inside the ~+-5 rep noise on this subset).  The raw +7 is mostly D12's 6 missing r2 rows.

## Target cases (bucket a)
| case | Ba r1/r2 | D12 r1/r2 |
| analyze-data_505 | PASS/PASS | PASS/FAIL |  +1
| analyze-data_484 | PASS/PASS | PASS/PASS |   0
| analyze-data_69  | FAIL/FAIL | PASS/PASS |  -2
Target net -1.  Off-target paired flips both ways (e.g. +formula-sof_72 x2, +collection-coverage_28 x2,
-formula-hard_26 x2, -moonshot-basic_169 x2): consistent with noise, no new failure class.

## Reading
The sentence makes the model print result tables, and those cost office.js reads: ojs/case +1.14 over D12
(rule allows +0.1) and ojs fail rate +5.5 pts.  The pass gain is within noise and the 3 target cases net -1.
Fails the KEEP rule on ojs/case; does not earn a 192 confirm.  If (a) is retried, phrase it so values come
from data already read (no extra read just to quote rows).

VERDICT Ba REVERT pass=37 base=30 ojs=3.84 base=2.70
