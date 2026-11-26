# cihc.debug — sql.txt content: is the SQL just SELECT-all?

Date: 2026-10-07 · Corpus: `/workspace/askbench-eval/cihc.debug/*/*/sql.txt` (78 files)
Asked as: `/prg /workspace/askbench-eval/cihc.debug all sql.txt check if the sql just select all?`

## Verdict

**Yes, almost entirely.** 1604 of 1640 statements (98%) carry no row filter.
70 of 78 files have **no WHERE anywhere**; only 8 files contain any filtered statement.
The plan -> `prg-ask.sh` builder path falls back to whole-table dumps (`t.*`, no WHERE), so answers
are picked out of full tables rather than narrowed to the key the question names.

## Totals (statements)

| kind | n | share | shape |
|---|---|---|---|
| select-all | 1376 | 84% | `SELECT t.rowid AS _row, t.* FROM "<tbl>" t` (no WHERE/LIMIT/GROUP BY) |
| JOIN, no WHERE | 226 | 14% | `SELECT a.rowid AS _row_a, b.rowid AS _row_b, a."..", b."..", FROM A a JOIN B b ON ..` (join partner, unfiltered) |
| JOIN + WHERE | 0 | 0% | none observed |
| `t.*` + WHERE | 36 | 2% | the only real filters |
| other (not SQL) | 2 | 0% | prose line `Focused OCCUPANCY % comparison from PACE summary table 1` |
| **total** | **1640** | | unique within file: 797 -> **843 duplicated** |

Files: **49** pure select-all · **21** select-all + unfiltered JOIN · **8** with >=1 WHERE.

## By arm (run dirs `<arm>.rN` folded)

| arm | files | pure select-all | files w/ WHERE | stmts | select-all | JOIN no-WHERE | `t.*`+WHERE |
|---|---|---|---|---|---|---|---|
| b2.on | 11 | 5 | 2 | 134 | 106 | 22 | 6 |
| b2.onx | 12 | 5 | 3 | 312 | 260 | 40 | 12 |
| b2s1.on | 5 | 5 | 0 | 40 | 40 | 0 | 0 |
| b2s1.onx | 7 | 6 | 0 | 138 | 114 | 24 | 0 |
| z272.on | 11 | 8 | 0 | 270 | 250 | 20 | 0 |
| z272.onx | 19 | 11 | 2 | 504 | 392 | 100 | 10 |
| z79.on | 13 | 9 | 1 | 242 | 214 | 20 | 8 |

## Findings

1. **No-WHERE is the default.** Filters appear only in 3 cases: `task-18618_v3`, `S3-18618-lccr012-2023`,
   `S3-7371-wtg12-outage` (e.g. `WHERE TRIM(UPPER(t."location")) = 'LC-CR-012' AND t."date" >= '2023-01-01' AND t."date" < '2024-01-01'`).
   Even those files mix in whole-table selects (only #3 and #5 below are filter-only).
2. **Every JOIN is unfiltered**: the join-partner leg (`_row_a`/`_row_b`) never carries the question's key.
3. **Every file is written >=2x.** Typically each statement appears exactly twice (uniq = stmts/2); some
   files repeat more (`z272.onx.r1/S1__CIH-04`: 12 stmts / 3 unique). The writer appends the SQL list twice.
4. **Non-SQL leak:** `z272.onx.r2/S2__soc-11-9072.00_task-21415_cv-be521f30/sql.txt` holds a prose
   description where a statement should be (sql.txt writer bug).

## Per file

| # | file | stmts | uniq | select-all | `t.*`+WHERE | JOIN (no WHERE) | other | pure select-all? |
|---|---|---|---|---|---|---|---|---|
| 1 | b2.on.r1/S1__CIH-04 | 6 | 3 | 6 | 0 | 0 | 0 | yes |
| 2 | b2.on.r1/S1__soc-19-1032.00_task-203_v1 | 44 | 22 | 36 | 0 | 8 | 0 | no |
| 3 | b2.on.r1/S3__S3-18618-lccr012-2023 | 2 | 1 | 0 | 2 | 0 | 0 | no |
| 4 | b2.on.r1/S4__soc-15-1241.00_task-18983_v2 | 56 | 28 | 48 | 0 | 8 | 0 | no |
| 5 | b2.on.r1/S4__soc-19-2043.00_task-18618_v3 | 4 | 2 | 0 | 4 | 0 | 0 | no |
| 6 | b2.on.r2/S1__CIH-04 | 6 | 3 | 6 | 0 | 0 | 0 | yes |
| 7 | b2.on.r2/S1__soc-19-1032.00_task-203_v1 | 2 | 1 | 2 | 0 | 0 | 0 | yes |
| 8 | b2.on.r2/S2__soc-11-9072.00_task-21415_cv-be521f30 | 2 | 1 | 0 | 0 | 2 | 0 | no |
| 9 | b2.on.r2/S4__soc-15-1241.00_task-18983_v2 | 4 | 2 | 0 | 0 | 4 | 0 | no |
| 10 | b2.on.r2/S4__soc-17-2111.00_task-21880_v2 | 6 | 3 | 6 | 0 | 0 | 0 | yes |
| 11 | b2.on.r2/S4__soc-19-2043.00_task-18618_v3 | 2 | 1 | 2 | 0 | 0 | 0 | yes |
| 12 | b2.onx.r1/S1__CIH-04 | 6 | 3 | 6 | 0 | 0 | 0 | yes |
| 13 | b2.onx.r1/S2__soc-11-9072.00_task-21415_cv-be521f30 | 4 | 2 | 4 | 0 | 0 | 0 | yes |
| 14 | b2.onx.r1/S3__S3-21830-seller-de-growing | 2 | 1 | 2 | 0 | 0 | 0 | yes |
| 15 | b2.onx.r1/S4__soc-17-2111.00_task-21880_v2 | 18 | 8 | 14 | 0 | 4 | 0 | no |
| 16 | b2.onx.r1/S4__soc-19-2043.00_task-18618_v3 | 48 | 24 | 32 | 4 | 12 | 0 | no |
| 17 | b2.onx.r2/S1__CIH-04 | 6 | 3 | 6 | 0 | 0 | 0 | yes |
| 18 | b2.onx.r2/S1__soc-17-2081.00_task-1366_v1 | 112 | 56 | 92 | 0 | 20 | 0 | no |
| 19 | b2.onx.r2/S2__soc-11-9072.00_task-21415_cv-be521f30 | 68 | 34 | 66 | 0 | 2 | 0 | no |
| 20 | b2.onx.r2/S2__soc-13-1023.00_task-1153_cv-cffb8073 | 20 | 10 | 18 | 0 | 2 | 0 | no |
| 21 | b2.onx.r2/S3__S3-18618-lccr012-2023 | 4 | 2 | 2 | 2 | 0 | 0 | no |
| 22 | b2.onx.r2/S3__S3-7371-wtg12-outage | 20 | 6 | 14 | 6 | 0 | 0 | no |
| 23 | b2.onx.r2/S4__soc-17-2111.00_task-21880_v2 | 4 | 2 | 4 | 0 | 0 | 0 | yes |
| 24 | b2s1.on.r1/S1__CIH-04 | 6 | 3 | 6 | 0 | 0 | 0 | yes |
| 25 | b2s1.on.r1/S1__CIH-07 | 8 | 4 | 8 | 0 | 0 | 0 | yes |
| 26 | b2s1.on.r1/S1__soc-19-1032.00_task-203_v1 | 12 | 6 | 12 | 0 | 0 | 0 | yes |
| 27 | b2s1.on.r2/S1__CIH-04 | 6 | 3 | 6 | 0 | 0 | 0 | yes |
| 28 | b2s1.on.r2/S1__CIH-07 | 8 | 4 | 8 | 0 | 0 | 0 | yes |
| 29 | b2s1.onx.r1/S1__CIH-04 | 6 | 3 | 6 | 0 | 0 | 0 | yes |
| 30 | b2s1.onx.r1/S1__CIH-07 | 8 | 4 | 8 | 0 | 0 | 0 | yes |
| 31 | b2s1.onx.r1/S1__soc-43-6014.00_task-20280_v1 | 10 | 5 | 10 | 0 | 0 | 0 | yes |
| 32 | b2s1.onx.r2/S1__CIH-04 | 6 | 3 | 6 | 0 | 0 | 0 | yes |
| 33 | b2s1.onx.r2/S1__CIH-07 | 8 | 4 | 8 | 0 | 0 | 0 | yes |
| 34 | b2s1.onx.r2/S1__soc-17-2081.00_task-1366_v1 | 4 | 2 | 4 | 0 | 0 | 0 | yes |
| 35 | b2s1.onx.r2/S1__soc-17-2112.01_task-16378_v1 | 96 | 40 | 72 | 0 | 24 | 0 | no |
| 36 | z272.on.r1/S1__CIH-04 | 6 | 3 | 6 | 0 | 0 | 0 | yes |
| 37 | z272.on.r1/S1__CIH-07 | 8 | 4 | 8 | 0 | 0 | 0 | yes |
| 38 | z272.on.r1/S2__soc-11-9072.00_task-21415_cv-be521f30 | 74 | 37 | 66 | 0 | 8 | 0 | no |
| 39 | z272.on.r1/S4__soc-15-1241.00_task-18983_v2 | 56 | 28 | 48 | 0 | 8 | 0 | no |
| 40 | z272.on.r1/S4__soc-15-2051.02_task-16274_v2 | 24 | 12 | 24 | 0 | 0 | 0 | yes |
| 41 | z272.on.r2/S1__CIH-07 | 8 | 4 | 8 | 0 | 0 | 0 | yes |
| 42 | z272.on.r2/S2__soc-11-9072.00_task-21415_cv-be521f30 | 70 | 35 | 66 | 0 | 4 | 0 | no |
| 43 | z272.on.r2/S4__soc-15-1241.00_task-18983_v2 | 6 | 3 | 6 | 0 | 0 | 0 | yes |
| 44 | z272.on.r2/S4__soc-15-2051.02_task-16274_v2 | 4 | 2 | 4 | 0 | 0 | 0 | yes |
| 45 | z272.on.r3/S1__CIH-04 | 6 | 3 | 6 | 0 | 0 | 0 | yes |
| 46 | z272.on.r3/S1__CIH-07 | 8 | 4 | 8 | 0 | 0 | 0 | yes |
| 47 | z272.onx.r1/S1__CIH-04 | 12 | 3 | 12 | 0 | 0 | 0 | yes |
| 48 | z272.onx.r1/S1__CIH-07 | 8 | 4 | 8 | 0 | 0 | 0 | yes |
| 49 | z272.onx.r1/S2__soc-11-9072.00_task-21415_cv-be521f30 | 80 | 37 | 72 | 0 | 8 | 0 | no |
| 50 | z272.onx.r1/S4__soc-15-2051.02_task-16274_v2 | 24 | 12 | 24 | 0 | 0 | 0 | yes |
| 51 | z272.onx.r1/S4__soc-19-2043.00_task-18618_v3 | 46 | 22 | 20 | 6 | 20 | 0 | no |
| 52 | z272.onx.r2/S1__CIH-04 | 6 | 3 | 6 | 0 | 0 | 0 | yes |
| 53 | z272.onx.r2/S1__CIH-07 | 8 | 4 | 8 | 0 | 0 | 0 | yes |
| 54 | z272.onx.r2/S1__soc-19-1032.00_task-203_v1 | 44 | 22 | 36 | 0 | 8 | 0 | no |
| 55 | z272.onx.r2/S2__soc-11-9072.00_task-21415_cv-be521f30 | 76 | 38 | 66 | 0 | 8 | 2 | no |
| 56 | z272.onx.r2/S4__soc-15-1241.00_task-18983_v2 | 4 | 2 | 4 | 0 | 0 | 0 | yes |
| 57 | z272.onx.r2/S4__soc-15-2051.02_task-16274_v2 | 24 | 12 | 24 | 0 | 0 | 0 | yes |
| 58 | z272.onx.r2/S4__soc-19-2041.00_task-1520_v1 | 30 | 15 | 18 | 0 | 12 | 0 | no |
| 59 | z272.onx.r2/S4__soc-19-2043.00_task-18618_v3 | 60 | 30 | 32 | 4 | 24 | 0 | no |
| 60 | z272.onx.r3/S1__CIH-04 | 6 | 3 | 6 | 0 | 0 | 0 | yes |
| 61 | z272.onx.r3/S1__CIH-07 | 8 | 4 | 8 | 0 | 0 | 0 | yes |
| 62 | z272.onx.r3/S1__soc-19-1032.00_task-203_v1 | 28 | 14 | 20 | 0 | 8 | 0 | no |
| 63 | z272.onx.r3/S2__soc-11-9072.00_task-21415_cv-be521f30 | 4 | 2 | 4 | 0 | 0 | 0 | yes |
| 64 | z272.onx.r3/S4__soc-15-1241.00_task-18983_v2 | 6 | 3 | 6 | 0 | 0 | 0 | yes |
| 65 | z272.onx.r3/S4__soc-19-2041.00_task-1520_v1 | 30 | 15 | 18 | 0 | 12 | 0 | no |
| 66 | z79.on.r1/S1__CIH-04 | 6 | 3 | 6 | 0 | 0 | 0 | yes |
| 67 | z79.on.r1/S1__CIH-07 | 8 | 4 | 8 | 0 | 0 | 0 | yes |
| 68 | z79.on.r1/S1__soc-19-1032.00_task-203_v1 | 6 | 2 | 6 | 0 | 0 | 0 | yes |
| 69 | z79.on.r1/S2__soc-17-2061.00_task-7393_v1 | 84 | 42 | 84 | 0 | 0 | 0 | yes |
| 70 | z79.on.r1/S4__soc-19-2041.00_task-1520_v1 | 6 | 3 | 6 | 0 | 0 | 0 | yes |
| 71 | z79.on.r1/S4__soc-19-2043.00_task-18618_v3 | 24 | 10 | 16 | 8 | 0 | 0 | no |
| 72 | z79.on.r2/S1__CIH-04 | 6 | 3 | 6 | 0 | 0 | 0 | yes |
| 73 | z79.on.r2/S1__CIH-07 | 8 | 4 | 8 | 0 | 0 | 0 | yes |
| 74 | z79.on.r2/S1__soc-17-2081.00_task-1366_v1 | 50 | 25 | 42 | 0 | 8 | 0 | no |
| 75 | z79.on.r2/S1__soc-43-6014.00_task-20280_v1 | 8 | 4 | 8 | 0 | 0 | 0 | yes |
| 76 | z79.on.r2/S2__soc-13-1023.00_task-1153_cv-cffb8073 | 10 | 5 | 10 | 0 | 0 | 0 | yes |
| 77 | z79.on.r2/S3__S3-3508-tx-hail-ay2023 | 4 | 2 | 0 | 0 | 4 | 0 | no |
| 78 | z79.on.r2/S4__soc-19-2041.00_task-1520_v1 | 22 | 11 | 14 | 0 | 8 | 0 | no |

## Method (reproduce)

Split each `sql.txt` on `;`, whitespace-normalise, classify each statement (upper-cased):
`JOIN` -> join (+/- WHERE); else `t.*` + ` WHERE ` -> where; else `t.*` with no `WHERE|LIMIT|GROUP BY` -> select-all;
else other. `uniq` = distinct normalised statements within the file.
Inline python over `glob('/workspace/askbench-eval/cihc.debug/*/*/sql.txt')` (2026-10-07).

## Evidence
- 78 files, 1640 statements: 1376 select-all / 226 JOIN-no-WHERE / 36 `t.*`+WHERE / 2 prose. [`/workspace/askbench-eval/cihc.debug/*/*/sql.txt`]
- select-all shape. [`cihc.debug/b2.on.r1/S1__CIH-04/sql.txt:1`]
- filtered example. [`cihc.debug/b2.on.r1/S3__S3-18618-lccr012-2023/sql.txt:1`]
- doubled file: 4 tables listed twice. [`cihc.debug/z272.on.r2/S1__CIH-07/sql.txt`]
- prose leak. [`cihc.debug/z272.onx.r2/S2__soc-11-9072.00_task-21415_cv-be521f30/sql.txt`]
