# prg + bin2md end-to-end bench (plan 70 Phase Z)

Arm: host (c10 WSL), direct bash.  bin2md = /usr/local/bin/bin2md.
Tool: `.github/skills/prg/bench/ask-bench.sh N` -> `prg-ask.sh files/ "$Q"` per case.

## Case set (deterministic)
- 10 `bench/sim-cases/*.json`; the question is `.query`.
- 10 more crossapp-cases-1224 cases with >= 1 `.xlsx` in `files/`, excluding the sim-cases.
  - They are ordered by `cksum(case id)` and the first 10 are taken.
  - The question is the first prose paragraph of `requirement.md`.

## Oracle (Z2)
For each sim-case, `.expected.sql` is a JOIN + CAST aggregate with `l.rowid AS _row`. It runs through `bin2md --query` on the `artifacts_dir` that prg-ask itself built.

The resulting `(row, a, key, agg, n)` rows must equal `.expected.gold` exactly. Before comparing, values are normalised as in `assert-native-vs-oracle.sh`:
- numbers rounded to 1e-9
- -0 mapped to 0
- ISO dates mapped back to epoch

`gold_hit` counts how many gold key addresses also appear among prg-ask's own cells. It is informative only and not gated.

## Run 1: keyword intent (PRG_ASK_NO_MODEL=1), warm artifacts -- the gate
`bash .github/skills/prg/bench/ask-bench.sh 20` -> rc=0
```
case	srcs	corpus_ms	sql_ms	total_ms	json_valid	cells	addressed	oracle	gold_hit
soc-11-1011.00_task-8830_cv-522e8bcd	12	34	63	377	1	314	258	PASS	20/20
soc-13-1011.00_task-12877_cv-e6c8020c	8	34	37	265	1	83	65	PASS	0/26
soc-15-1211.00_task-3483_v4	14	38	47	615	1	1553	1353	PASS	200/240
soc-17-1021.00_task-3520_v2	10	35	57	417	1	1270	53	PASS	17/17
soc-19-1011.00_task-5413_v4	17	37	52	569	1	304	271	PASS	15/15
soc-21-1091.00_task-9226_v2	12	39	25	254	1	34	27	PASS	0/12
soc-23-1012.00_task-19044_cv-be521f30	15	35	43	384	1	631	540	PASS	45/45
soc-25-1011.00_task-5662_v1	11	38	46	483	1	462	71	PASS	23/23
soc-27-2022.00_task-1751_v2	9	35	39	264	1	69	12	PASS	0/6
soc-29-1031.00_task-322_v2	45	34	30	555	1	64	56	PASS	0/4
soc-29-2036.00_task-22834_v2	7	42	29	280	1	24	18	-	-
soc-15-2021.00_task-7367_v2	10	39	56	321	1	444	300	-	-
soc-17-3011.00_task-21938_v1	7	34	27	183	1	41	28	-	-
soc-19-1012.00_task-7485_v2	12	35	36	502	1	44	33	-	-
soc-19-2031.00_task-1507_v2	11	44	33	438	1	29	23	-	-
soc-11-3031.03_task-15668_cv-5c79b4c9	7	37	28	295	1	42	33	-	-
soc-19-1029.04_task-184_v1	13	37	46	466	1	124	99	-	-
soc-11-2032.00_task-21242_cv-522e8bcd	6	39	29	198	1	24	19	-	-
soc-13-2071.00_task-18947_v2	16	38	26	383	1	59	49	-	-
soc-17-2131.00_task-9001_v2	7	35	42	490	1	156	137	-	-
cases=20 json_valid=20/20 oracle=10/10 p50_ms corpus=37 sql=38 total=383 model=0
PASS
```
Cold artifacts (first run on this box, before the pick fix; the fix does not touch the corpus step): p50 corpus=321 ms, sql=32 ms, total=698 ms; the largest corpus build was 959 ms (soc-15-2021, 10 srcs).

## Run 2: with the model (ASK_BENCH_MODEL=1, prg-llm.sh intent)
rc=1:
- 20/20 json_valid, oracle 10/10 PASS, p50 total=2988 ms.
- 5 xlsx cases have 0 cells:
  - soc-29-1031
  - soc-29-2036
  - soc-17-3011
  - soc-19-1012
  - soc-11-2032

On those five, the model's terms hit no column name, so no table was picked. The model call itself costs about 2.5 s of the roughly 3 s total. The corpus and SQL steps stay under 150 ms.
```
FAIL addressed=0 soc-29-2036.00_task-22834_v2
FAIL addressed=0 soc-17-3011.00_task-21938_v1
FAIL addressed=0 soc-19-1012.00_task-7485_v2
FAIL addressed=0 soc-11-2032.00_task-21242_cv-522e8bcd
case	srcs	corpus_ms	sql_ms	total_ms	json_valid	cells	addressed	oracle	gold_hit
soc-11-1011.00_task-8830_cv-522e8bcd	12	41	101	3267	1	362	263	PASS	8/20
soc-13-1011.00_task-12877_cv-e6c8020c	8	36	57	2804	1	200	133	PASS	26/26
soc-15-1211.00_task-3483_v4	14	40	79	3246	1	2564	983	PASS	200/240
soc-17-1021.00_task-3520_v2	10	37	64	2713	1	694	17	PASS	17/17
soc-19-1011.00_task-5413_v4	17	38	41	3099	1	99	66	PASS	15/15
soc-21-1091.00_task-9226_v2	12	40	48	2999	1	84	52	PASS	12/12
soc-23-1012.00_task-19044_cv-be521f30	15	40	80	2635	1	219	140	PASS	0/45
soc-25-1011.00_task-5662_v1	11	37	43	3617	1	146	24	PASS	23/23
soc-27-2022.00_task-1751_v2	9	40	122	3180	1	245	140	PASS	6/6
soc-29-1031.00_task-322_v2	45	38	16	2768	1	0	0	PASS	0/4
soc-29-2036.00_task-22834_v2	7	39	16	2790	1	0	0	-	-
soc-15-2021.00_task-7367_v2	10	38	27	2978	1	120	80	-	-
soc-17-3011.00_task-21938_v1	7	45	15	3274	1	0	0	-	-
soc-19-1012.00_task-7485_v2	12	39	17	3201	1	0	0	-	-
soc-19-2031.00_task-1507_v2	11	41	29	3006	1	17	11	-	-
soc-11-3031.03_task-15668_cv-5c79b4c9	7	42	45	2602	1	34	17	-	-
soc-19-1029.04_task-184_v1	13	41	69	2845	1	100	40	-	-
soc-11-2032.00_task-21242_cv-522e8bcd	6	38	15	2874	1	0	0	-	-
soc-13-2071.00_task-18947_v2	16	36	138	2895	1	1973	78	-	-
soc-17-2131.00_task-9001_v2	7	33	90	3513	1	78	36	-	-
cases=20 json_valid=20/20 oracle=10/10 p50_ms corpus=39 sql=46 total=2988 model=1
FAILED: 5
```

## Fix made in Phase Z (prg-ask.sh table pick)
**Before:** 3 of the 10 sim-cases (soc-17, soc-25, soc-27) had `addressed=0`. In each, a csv table outscored every xlsx table on keyword hits. Only xlsx cells carry `a`, so the answer had no addresses.

**Fix:** when the top-score pick contains no xlsx, prg-ask now adds the best-scoring xlsx table that has a column hit.

**After:**
| case | addressed | gold_hit |
|---|---|---|
| soc-17 | 53 | 17/17 |
| soc-25 | 71 | 23/23 |
| soc-27 | 12 | 0/6 |

## Speed per step (p50, keyword, 20 cases)
| step | warm (ms) | cold (ms) |
|---|---|---|
| corpus (prg-silo / bin2md --corpus, cached when sources are unchanged) | 37 | 321 |
| SQL (bin2md --query, all picks) | 38 | 32 |
| total prg-ask | 383 | 698 |
| model intent (prg-llm.sh), when enabled | ~2500 | ~2500 |

## Known gaps (measured above)
- **Model intent sometimes picks nothing.** With the model on, 5/10 random xlsx cases got 0 cells: the model's terms do not match the column vocabulary. The keyword fallback does not have this problem.
- **The keyword pick is not the answer.** `gold_hit` is 0 on 4/10 sim-cases (soc-13, soc-21, soc-27, soc-29). The aggregate JOIN in `expected.sql` is still the model's job; prg-ask returns candidate cells, not the computed answer.
- **csv/pptx/docx/pdf tables never get an address.** Only xlsx cells carry `a`.

## Phase Y: one answer, two folders (prg-ask runs prg-raw beside SQL)
`ask-bench.sh 20`. Before = the run at the start of Phase Y; after = with the named-table pin and prg-raw.
| metric | before | after |
|---|---|---|
| sim-case gold_hit full | 6/10 (0/26 soc-13, 0/12 soc-21, 0/6 soc-27, 0/4 soc-29) | 10/10 |
| cells soc-13 / 21 / 27 / 29 | 83 / 34 / 69 / 64 | 395 / 168 / 257 / 350 |
| sql_ms p50 | 38 | 88 |
| token_stream arm DIR (raw) hits | n/a (OUT only, inline rg) | 4 (soc-19-1029.04) |
| uncovered[] rows (ledger null: no reader) | n/a | 5 |
| trunc / replay | n/a | 0 / 20 of 20 PASS |
| total prg-ask p50 | 743 ms | 990 ms |

- **Named-table pin.** If the question names a table as `"file.xlsx" [Sheet]`, prg-ask picks that table and all its columns first, then adds the keyword picks. This fixed the 4 gold_hit misses, where the keyword score had picked a sibling workbook.
- **prg-raw speed.** On soc-15-2021 the term `cell` matched `"k":"cell"` in every .prg.jsonl row: 178k lines, and jq took 49.7 s. The OUT arm now has its own rg line for *.prg.jsonl, anchored inside the `"v":"…"` string; the hits are the same, and it now takes 0.47 s. Every rg has `--sort path`, so a replay gives the same output.
- **Known gap (unchanged):** model intent sometimes still picks nothing. csv/pptx/docx/pdf cells have no `a`.
