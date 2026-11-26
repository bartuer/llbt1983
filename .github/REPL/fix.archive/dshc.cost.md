# dshc week: bench cost, 2026-11-09 (Mon) .. 2026-11-13 (Fri)

Measured 2026-11-14 ~14:20Z on CPC-bazho-03PFZ (c07).  Runs = every `cli eval --ls` row started 11-09..11-13 (122);
cases run = n of the `calls` column (calls/n); LLM calls = the `calls` column summed.  Commits: dshc.commits.md.

The week: Mon 11-09 automode plan 01 (mai -> luna/astra model switch on rbcb09, 5 runs); Tue 11-10 ds onboarding
(lserver plan 21 DSF Substrate row + reasoning, OA plan 58 merge of Chi's dsf-substrate, wserver omni path, automode
02.dshc master plan) -- no bench rows; Wed 11-11 .. Fri 11-13 the dshc hill climb (cluster 161-169).

## By day

| Day       | Runs    | Cases run | PASS / graded           | Errors  | LLM calls  | Calls/case | Wall h    | What ran                                      |
|-----------|---------|-----------|-------------------------|---------|------------|------------|-----------|-----------------------------------------------|
| 11-09 Mon | 5       | 23        | 11/23 (47.8%)           | 0       | 109        | 4.7        | 0.4       | automode 01 sw01: mai, mai2luna, switch smoke |
| 11-10 Tue | 0       | 0         | -                       | 0       | 0          | -          | 0         | ds onboarding (code, no bench)                |
| 11-11 Wed | 48      | 788       | 752/783 (96.0%)         | 9       | 4,505      | 5.7        | 21.3      | dshc30 hill climb + 162 dsf smokes            |
| 11-12 Thu | 56      | 3,257     | 2,621/3,251 (80.6%)     | 156     | 20,192     | 6.2        | 97.3      | dshc57 / dshc192 waves (163-169)              |
| 11-13 Fri | 13      | 983       | 644/983 (65.5%)         | 78      | 3,955      | 4.0        | 20.0      | dshc192 D12 vs sol control, fills             |
| **Total** | **122** | **5,051** | **4,028/5,040 (79.9%)** | **243** | **28,761** | **5.7**    | **139.1** |                                               |

## By case set

| Set                          | Plan         | Runs    | Cases     | PASS                    | Errors  | LLM calls  | Calls/case | Wall h    |
|------------------------------|--------------|---------|-----------|-------------------------|---------|------------|------------|-----------|
| dshc192                      | 169/167      | 23      | 2,269     | 1,508/2,269 (66.5%)     | 195     | 13,446     | 5.9        | 66.9      |
| dshc57                       | 166/167      | 36      | 1,838     | 1,639/1,838 (89.2%)     | 34      | 9,647      | 5.2        | 46.6      |
| dshc30                       | 162/163      | 32      | 830       | 799/826 (96.7%)         | 3       | 4,855      | 5.8        | 21.2      |
| dshc (smoke and verify runs) | 162          | 19      | 65        | 56/62 (90.3%)           | 8       | 560        | 8.6        | 2.7       |
| agree10                      | 162 A.GA     | 2       | 20        | 13/20 (65.0%)           | 0       | 131        | 6.5        | 0.8       |
| rbcb09 sw01                  | automode 01  | 5       | 23        | 11/23 (47.8%)           | 0       | 109        | 4.7        | 0.4       |
| rbcb09/h4 smokes             | 162 I, w153d | 5       | 6         | 2/2 (100%)              | 3       | 13         | 2.2        | 0.4       |
| **Total**                    |              | **122** | **5,051** | **4,028/5,040 (79.9%)** | **243** | **28,761** | **5.7**    | **139.1** |

## By model

| Model                                 | Runs    | Cases     | PASS                    | LLM calls  | Calls/case |
|---------------------------------------|---------|-----------|-------------------------|------------|------------|
| ds-4.1-flash-dev (DSF via OA flights) | 92      | 3,945     | 3,234/3,945 (82.0%)     | 24,568     | 6.2        |
| 6.1-sol (control)                     | 11      | 784       | 537/779 (68.9%)         | 2,696      | 3.4        |
| mai-code-1-flash                      | 7       | 137       | 91/137 (66.4%)          | 577        | 4.2        |
| 5.6-luna                              | 5       | 120       | 104/116 (89.7%)         | 508        | 4.2        |
| dsf (dsh path + 162 smokes)           | 6       | 64        | 61/62 (98.4%)           | 407        | 6.4        |
| - (switch smoke)                      | 1       | 1         | 1/1                     | 5          | 5.0        |
| **Total**                             | **122** | **5,051** | **4,028/5,040 (79.9%)** | **28,761** | **5.7**    |

## Notes

- Run status: 110 ok, 6 partial (e.g. `133/190<192`), 6 aborted (2 dshc ran 0 cases; w153d onx 0/2).
- Wall ~139 h is a slight undercount: the 2 dsh163 runs (11-12) record no wall time.
- 11-13's lower pass rate is the mix, not a drop: mostly dshc192 (the hard set), and most of its 78 errors are the
  6.1-sol control runs (sol-ctl, 19 errors each).
- Grader drift: dshc192.sub.Bb on cj08 graded with AL:f79518ff4, the other 11-13 runs with AL:270b9e2f8 (tick DRIFT
  excel-cihc-grader, minority c02, cj08).  11-09 sw01 used AL:eef287f8c (before the 11-11 roll).  Not re-graded.
- History: first version (fa93936c) covered 11-11..11-13 only; widened to the week 14:20Z.
