# h4.28 per-case stability — all onx runs, ERROR excluded

Requested 2026-10-11 by `/room`. Data comes from c02 `/workspace/askbench-eval/h4.*/meta.json` where `set=="h4.28"` and the arm is `onx`. That is 60 iters, including complete, partial and aborted ones, listed below. Rows are the `verdict` lines in each iter's `shard.*/ledger.jsonl`.

## Method

- **Counted:** PASS and FAIL. ERROR is excluded from the rate and shown only in column E. ERROR covers infra failures such as the t3l wwwrootsdx crash ([triple_plan_loop.md](triple_plan_loop.md) RCA) and z97 overload. RETRY is not counted.
- **Categories:**
  - **always success:** FAIL = 0 across all 60 iters.
  - **seldom success:** pass rate below 50%.
  - **random flaky:** everything else, meaning passes usually but has failed at least once.
  - The `last10` column is the chronological P/F sequence of the 10 newest non-ERROR rows. It shows whether a flaky case has recently stabilised. The early iters (h4, z1, z87–z89) were broken builds, and most of the FAILs on S1/CIH sit there.
- **Source files:** the files in the case input folder, excluding `.prg.` sidecars and hidden files.
  - soc and S3 cases: `crossapp-cases-1224/cases/<id>/files`.
  - CIH cases: the corpus the bench actually stages, `/workspace/.cihc79/corpus/<id>` (written by `cihc/z-bench.py corpus_copy`).
  - p54 cases: the case `files/` dir.
- **prg tables / data points source (2026-10-11 re-collect):** taken from the live GHCP session `files/prg/<corpus>/case.prg.db` + `*.prg.jsonl` of the newest iter t3l.onx.r2 on c02, NOT from the h4.debug commit copy (debug-collect skips files >2 MB, so 86/187 recent session dbs never reached git). Staged uncommitted at `c02:/workspace/h4.prgdb/t3l.onx.r2/<case>/` (db + schema + .built + SOURCE=sid). See [Session prg collect](#session-prg-collect).
- **prg tables:** the tables in `case.prg.db`, excluding `_*` and `sqlite_*`.
- **data points:** cell rows in the `*.prg.jsonl` files, meaning `k=="cell"` with an `a` (A1) address.
  - The p54 cases are single-workbook cases with 0.2 to 0.5 M cells, which is 10 to 100 times larger than the others.
- **succ avg calls:** the mean tool calls over PASS rows.
- **succ final officejs:** the tool route of the newest PASS trace under `/workspace/ssg-sim/pair_*/rN/onx/traces/<S>__<case>-*/aserver/<sid>/events.jsonl` on c02. It shows the steps from `ctxcore-officejs.js` → `runOfficeJs.js` through to the last `excel_interact_document` write, with the target sheet in brackets.

## Totals

|                | cases |
|----------------|-------|
| always success | 1     |
| random flaky   | 24    |
| seldom success | 3     |

All 28 cases combined: PASS 855 / FAIL 239 (78.2% excluding ERROR), plus 81 ERROR.

## Per case

| case | utterance | src files | prg.db tables | data points (cells w/ address) | category | fail | succ | rate | succ avg calls | E | last10 | succ final officejs (iter: route) |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| S2/soc-25-4031.00 | Build one sheet comparing Reference transactions (PLS item 3.07) across the annual reports across all documents. Sheet name "Comparison": one row per document, … | 15 | 53 | 3,330 | **always success** | 0 | 33 | 100% | 5.2 | 2 | `PPPPPPPPPP` | t3l.onx.r2 (4 calls): ask → summary → ctxcore-officejs.js --workbook → runOfficeJs.js[Comparison] → plan → excel_interact_document[Comparison] |
| S4/soc-19-4061.00 | Which CARE2 participants consented between 2023-10-01 and 2023-11-30, and does the enrollment recon agree on their consent date? | 12 | 23 | 3,884 | **random flaky** | 2 | 37 | 95% | 6.8 | 0 | `PPPPPPPPPP` | t3l.onx.r2 (11 calls): ask → summary → ctxcore-officejs.js --workbook → runOfficeJs.js → excel_interact_document → excel_interact_document[ctxcore_log] → excel_interact_document[ctxcore] → excel_interact_document[ctxcore_work] |
| S1/soc-17-2081.00 | For every analyte reported in the 2H2024 report (rev1) tables, list on an 'MW3_Exceedances' sheet the analytes whose MW-3 result in the master workbook's 2024-2… | 9 | 44 | 11,495 | **random flaky** | 2 | 33 | 94% | 9.2 | 3 | `PPPPPPPPPP` | t3l.onx.r2 (7 calls): ask → summary → ctxcore-officejs.js --workbook → runOfficeJs.js → excel_interact_document |
| S3/S3-18618-lccr012-2023 | In AQ_export_LowerCedar_GWlevel_dailymean_20150101-20241231.csv, for location LC-CR-012 during calendar 2023: how many daily values are there, what are the mini… | 13 | 25 | 46,310 | **random flaky** | 2 | 31 | 94% | 7.0 | 2 | `PPPPPPPPPP` | t3l.onx.r2 (6 calls): ask → summary → excel_interact_document → ctxcore-officejs.js --workbook → runOfficeJs.js → ctxcore-officejs.js --workbook → runOfficeJs.js[Answer] → excel_interact_document[Answer] |
| S4/soc-19-2043.00 | What manual water levels were recorded at site LC-BV-001 from 2021 through 2022, across the 2021 master sheet and the 2022 clean export? | 13 | 25 | 46,310 | **random flaky** | 2 | 27 | 93% | 7.0 | 17 | `PFFPPPPPPP` | t3l.onx.r2 (10 calls): ask → summary → excel_interact_document → ctxcore-officejs.js --workbook → runOfficeJs.js → excel_interact_document[ctxcore] → excel_interact_document[Sheet1] → excel_interact_document[LC-BV-001 Levels] |
| S4/soc-15-1241.00 | Which GL lines hit project CIP-2025-114 between 2025-06-01 and 2025-08-31, and are they in the budget tracker's 09/12 GL paste? | 11 | 33 | 2,444 | **random flaky** | 3 | 34 | 92% | 6.7 | 0 | `PPPPPPPPPP` | t3l.onx.r2 (5 calls): ask → ctxcore-officejs.js --workbook → runOfficeJs.js → excel_interact_document |
| S3/S3-3508-tx-hail-ay2023 | In CLM_PROP_ALLPERIL_20150101_20240630.csv, for Texas HAIL claims with accident year 2023: how many claims are there, what is total INCD_LOSS, and which claim (… | 10 | 26 | 17,648 | **random flaky** | 3 | 29 | 91% | 7.4 | 1 | `PPPPPPPPPP` | t3l.onx.r2 (6 calls): ask → excel_interact_document → summary → ctxcore-officejs.js --workbook → runOfficeJs.js['Answer'] → plan |
| S3/S3-7380-fac1050-w44 | In backtest_detail.csv, for facility_id 1050 in week W44: how many store-day rows are there, what are total act_cases and total delta, and which store_id/day ro… | 17 | 23 | 3,032 | **random flaky** | 4 | 34 | 89% | 7.1 | 2 | `PPPPPPPPPP` | t3l.onx.r2 (7 calls): ask → summary → ctxcore-officejs.js --workbook → runOfficeJs.js['Answer'] → plan → excel_interact_document |
| S1/soc-17-2112.01 | For each Appendix A participant in the signed Formative 2 report who has at least one severity-3 observation in the notes master, list on a 'Sev3_Findings' shee… | 17 | 43 | 3,529 | **random flaky** | 4 | 33 | 89% | 9.8 | 1 | `FPPPPPPPPP` | t3l.onx.r2 (8 calls): ask → summary → ctxcore-officejs.js --workbook → runOfficeJs.js['Sev3_Findings'] → excel_interact_document |
| S4/soc-17-2111.00 | Which incidents involved K. Ramsey between 2024-12-01 and 2025-07-31, per the FY25 incident log and the Origami export? | 10 | 16 | 1,630 | **random flaky** | 4 | 30 | 88% | 7.0 | 0 | `PPPPPPPPPP` | t3l.onx.r2 (5 calls): ask → summary → ctxcore-officejs.js --workbook → runOfficeJs.js → plan → excel_interact_document[ctxcore] |
| S3/S3-21830-seller-de-growing | In seller_pulse_frame_2024Q4.csv, for sellers with country DE and segment Growing: how many sellers are there, what is their total gmv_90d, and which seller has… | 11 | 16 | 48,743 | **random flaky** | 5 | 36 | 88% | 5.9 | 2 | `PPPPPPPPFP` | t3l.onx.r2 (6 calls): ask → summary → excel_interact_document → ctxcore-officejs.js --workbook → runOfficeJs.js[Answer] → plan → ctxcore-officejs.js --workbook → runOfficeJs.js |
| S2/soc-11-9179.01 | Build one sheet comparing Registered members (this quarter vs prior quarter) across the quarterly business reviews across all documents. Sheet name "Comparison"… | 15 | 17 | 2,106 | **random flaky** | 5 | 33 | 87% | 5.5 | 0 | `FPPPPPPPPP` | t3l.onx.r2 (4 calls): ask → summary → ctxcore-officejs.js --workbook → runOfficeJs.js[Comparison] → excel_interact_document[Comparison] |
| S2/soc-19-4031.00 | Build one sheet comparing the Water (% w/w, ASTM E1064 KF) test result of each certificate of analysis across all documents. Sheet name "Comparison": one row pe… | 14 | 24 | 2,443 | **random flaky** | 5 | 33 | 87% | 5.2 | 1 | `PFPPPPPPPP` | t3l.onx.r2 (4 calls): ask → summary → ctxcore-officejs.js --workbook → runOfficeJs.js[Comparison] → excel_interact_document[Comparison] |
| S4/soc-15-2051.02 | For site 103, which paper CRFs were received and which Rave queries were opened between 2024-08-01 and 2024-11-30? | 8 | 17 | 2,148 | **random flaky** | 6 | 39 | 87% | 8.2 | 4 | `PPPPPPPPPP` | t3l.onx.r2 (12 calls): ask → summary → ctxcore-officejs.js --workbook → runOfficeJs.js → excel_interact_document → plan |
| S3/S3-7371-wtg12-outage | In HRW_10min_202408.csv, for asset WTG-12: how many 10-minute intervals have p_avg_mw <= 0 in August 2024, and at what ts_local did the long outage start (first… | 17 | 9 | 413 | **random flaky** | 5 | 32 | 86% | 7.4 | 2 | `FPPPPPPPPP` | t3l.onx.r2 (5 calls): ask → summary → ctxcore-officejs.js --workbook → runOfficeJs.js[Answer] → ctxcore-officejs.js --workbook → runOfficeJs.js → excel_interact_document[Answer] |
| S3/S3-19573-fl-hotel | In MA_427_facility_scores_US_2024Q3_delivery.csv, for Hotel facilities in state FL: how many facilities are there, what is the sum of score_composite, and which… | 10 | 25 | 2,748 | **random flaky** | 5 | 31 | 86% | 5.7 | 1 | `PFPPPPPPPP` | t3l.onx.r2 (5 calls): ask → summary → ctxcore-officejs.js --workbook → runOfficeJs.js['Answer'] → plan → excel_interact_document[Answer] |
| S4/soc-19-2041.00 | Which samples were taken at station BC-3 between 2024-08-01 and 2024-09-30, matched by sample day between the AWQMS upload and the nutrients working EDD? | 19 | 22 | 21,632 | **random flaky** | 5 | 28 | 85% | 7.4 | 1 | `PPPPPPPFPP` | t3l.onx.r2 (9 calls): ask → summary → excel_interact_document → ctxcore-officejs.js --workbook → runOfficeJs.js → plan |
| S2/soc-11-9072.00 | Build one sheet comparing OCCUPANCY % (actual, last year, budget) across the PACE summaries across all documents. Sheet name "Comparison": one row per document,… | 11 | 45 | 8,763 | **random flaky** | 6 | 31 | 84% | 6.9 | 3 | `PPPPPPPPPP` | t3l.onx.r2 (6 calls): ask → summary → ctxcore-officejs.js --workbook → runOfficeJs.js[Comparison] → excel_interact_document[Comparison] |
| S2/soc-13-1023.00 | Build one sheet comparing the price of MSC part 09348852 (list and current agreement price -- not the proposed price) across the price agreements across all doc… | 6 | 12 | 910 | **random flaky** | 6 | 31 | 84% | 5.7 | 3 | `PPPPPPPPPP` | t3l.onx.r2 (4 calls): ask → summary → ctxcore-officejs.js --workbook → runOfficeJs.js[Comparison] → excel_interact_document[Comparison] |
| S1/soc-19-1032.00 | For every plot in Ray's typed plot-location notes that sits in stand KC-5 per the CFI 2014 summary, list on a 'KC5_Plots' sheet: Plot, Stand, BA/ac, Dominant sp… | 12 | 55 | 16,754 | **random flaky** | 7 | 33 | 82% | 10.3 | 0 | `FPPPPPPPPP` | t3l.onx.r2 (8 calls): ask → summary → ctxcore-officejs.js --workbook → runOfficeJs.js → excel_interact_document |
| S2/soc-17-2061.00 | Build one sheet comparing the VDD_CORE recommended operating range (min, typ, max) across the XM8000 datasheet revisions across all documents. Sheet name "Compa… | 18 | 189 | 5,658 | **random flaky** | 11 | 37 | 77% | 10.6 | 6 | `PPPPPPPPPP` | t3l.onx.r2 (10 calls): ask → summary → excel_interact_document → ctxcore-officejs.js --workbook → runOfficeJs.js[Comparison] → plan |
| S1/soc-43-6014.00 | Using the as-of date and merge fields in 'COI reminder letter - MERGE MASTER.docx', put every vendor on the Vendors tab whose COI expired before the letter date… | 8 | 5 | 296 | **random flaky** | 12 | 38 | 76% | 8.4 | 5 | `PPPPPPPPPF` | t3l.onx.r1 (7 calls): ask → summary → ctxcore-officejs.js --workbook → runOfficeJs.js → excel_interact_document[Vendors] → excel_interact_document → plan → excel_interact_document[Merge_Output] |
| S1/CIH-07 | Input the new shipment into Inbound_Containers using the provided packing list, commercial invoice, and approved HS code reference. Add one row per HS code. If … | 4 | 4 | 47 | **random flaky** | 12 | 34 | 74% | 5.8 | 4 | `PPPPPPPPPP` | t3l.onx.r2 (6 calls): ask → summary → ctxcore-officejs.js --workbook → runOfficeJs.js['Inbound_Containers'] → excel_interact_document |
| S1/CIH-04 | Cross-reference CIH-04-Review-Guidelines.docx with CIH-04-Claims-Raw.xlsx and complete CIH-04-Claims-Report-Template.xlsx. Do not return CSV. Include the source… | 3 | 3 | 58 | **random flaky** | 18 | 30 | 62% | 7.7 | 4 | `PPPPPPPPPP` | t3l.onx.r2 (6 calls): summary → ctxcore-officejs.js --workbook → runOfficeJs.js → excel_interact_document → excel_interact_document[Review_Output] |
| S4/p54-supply-chain-bench-123 | Using the Shipments and Lane_Master tabs in this workbook, create two new worksheets named 'Feasibility_Table' and 'Lane Assignment'. Do not modify any existing… | 1 | 6 | 411,719 | **random flaky** | 21 | 22 | 51% | 9.8 | 4 | `FFPPFPFPPP` | t3l.onx.r2 (11 calls): summary → ctxcore-officejs.js --workbook → runOfficeJs.js → excel_interact_document |
| S4/p54-finbench-169 | Transform the new GL lines in order to transfer them into the forecast data sheet and compare actuals to forecast and budget. Assign a P&L category to all GL li… | 1 | 1 | 228,427 | **seldom success** | 24 | 22 | 48% | 10.1 | 3 | `PFFFPFPFFF` | p55z3.onx.r1 (11 calls): ask → summary → ctxcore-officejs.js --workbook → runOfficeJs.js → excel_interact_document → excel_interact_document[SOURCE_DATA] → excel_interact_document[GL_Transfer] |
| S4/p54-consulting-bench-65 | Develop a Consolidated Sales by Revenue type schedule | 1 | 2 | 512,290 | **seldom success** | 28 | 17 | 38% | 7.9 | 6 | `FFFPPPPPPP` | t3l.onx.r2 (8 calls): ask → summary → ctxcore-officejs.js --workbook → runOfficeJs.js['Sales] → excel_interact_document |
| S4/p54-finbench-170 | Update the November forecast with actuals. Hard copy off to the right a version of the November forecast values for reference. Pivot the GL lines to mirror the … | 1 | 2 | 441,087 | **seldom success** | 32 | 7 | 18% | 9.4 | 4 | `FFFFFFPPPP` | t3l.onx.r2 (10 calls): ask → summary → ctxcore-officejs.js --workbook → runOfficeJs.js → excel_interact_document → excel_interact_document[SOURCE_DATA] → excel_interact_document[source_data2] |
## Session prg collect

Source: `c02:/root/.officeagent-on/copilot/session-state/<sid>/files/prg/<dir>/` for t3l.onx.r2. All 28 are present. When a session has several prg dirs, the one with the most source files is used. The db and jsonl sizes show which files the 2 MB debug-collect cap dropped from h4.debug.

| case                          | sid      | prg dir           | db MB | jsonl MB | >2MB (skipped in git) |
|-------------------------------|----------|-------------------|-------|----------|-----------------------|
| S1/CIH-04                     | 156a3779 | CIH-04-276036305  | 0.0   | 0.0      | -                     |
| S1/CIH-07                     | bfeea87a | CIH-07-1654170882 | 0.0   | 0.0      | -                     |
| S1/soc-17-2081.00             | 71433a4c | files-1459678471  | 0.4   | 7.9      | jsonl                 |
| S1/soc-17-2112.01             | fb5bb003 | files-4035334806  | 0.2   | 1.5      | -                     |
| S1/soc-19-1032.00             | b55eabc7 | files-1517275276  | 0.3   | 4.3      | jsonl                 |
| S1/soc-43-6014.00             | 202770d7 | files-387489788   | 0.0   | 0.1      | -                     |
| S2/soc-11-9072.00             | 904d04e8 | files-1909598685  | 0.6   | 4.6      | jsonl                 |
| S2/soc-11-9179.01             | 9be0ebba | files-4131734793  | 0.1   | 0.4      | -                     |
| S2/soc-13-1023.00             | 93225de8 | files-2930375850  | 0.2   | 1.4      | -                     |
| S2/soc-17-2061.00             | bcd3f15a | files-731148625   | 1.1   | 6.6      | jsonl                 |
| S2/soc-19-4031.00             | 642e3648 | files-3133655672  | 0.1   | 0.5      | -                     |
| S2/soc-25-4031.00             | 4ac1e837 | files-3930027343  | 0.3   | 1.2      | -                     |
| S3/S3-18618-lccr012-2023      | a4d07b78 | files-3307165597  | 19.0  | 94.3     | db, jsonl             |
| S3/S3-19573-fl-hotel          | 87c2cce9 | files-2077817505  | 23.1  | 118.9    | db, jsonl             |
| S3/S3-21830-seller-de-growing | 85d96970 | files-1857850347  | 12.9  | 92.2     | db, jsonl             |
| S3/S3-3508-tx-hail-ay2023     | 165bb925 | files-2594126283  | 6.6   | 63.0     | db, jsonl             |
| S3/S3-7371-wtg12-outage       | 69477c68 | files-3479285027  | 15.5  | 79.2     | db, jsonl             |
| S3/S3-7380-fac1050-w44        | d280bb88 | files-3543584602  | 7.7   | 63.9     | db, jsonl             |
| S4/p54-consulting-bench-65    | c7f6c300 | files-1669460086  | 4.9   | 61.5     | db, jsonl             |
| S4/p54-finbench-169           | a9bf4d85 | files-1305965364  | 2.4   | 28.2     | db, jsonl             |
| S4/p54-finbench-170           | 0c096e41 | files-2668771752  | 11.7  | 52.8     | db, jsonl             |
| S4/p54-supply-chain-bench-123 | c57ad82a | files-4114872386  | 8.0   | 43.5     | db, jsonl             |
| S4/soc-15-1241.00             | a6313bf6 | files-3872337717  | 0.2   | 0.8      | -                     |
| S4/soc-15-2051.02             | eb788adb | files-1198085760  | 0.1   | 0.5      | -                     |
| S4/soc-17-2111.00             | f976bbcc | files-2423845441  | 0.1   | 0.4      | -                     |
| S4/soc-19-2041.00             | fb9e16b5 | files-4203380758  | 0.3   | 3.3      | jsonl                 |
| S4/soc-19-2043.00             | 7c165f8f | files-3307165597  | 19.0  | 94.3     | db, jsonl             |
| S4/soc-19-4061.00             | c4c35163 | files-2959181165  | 0.2   | 0.8      | -                     |

- 11/28 case.prg.db files and 16/28 jsonl sets exceed 2 MB. The largest db is 23.1 MB and the largest jsonl is 118.9 MB, all under the 128 MB LFS limit.
- Values that changed in the Per case table: S2/soc-25-4031.00 47/3,330 → 53/3,330; S1/soc-17-2081.00 43/11,495 → 44/11,495; S3/S3-3508-tx-hail-ay2023 24/16,826 → 26/17,648; S3/S3-7380-fac1050-w44 24/3,032 → 23/3,032; S1/soc-17-2112.01 45/3,529 → 43/3,529; S3/S3-21830-seller-de-growing 15/48,743 → 16/48,743; S3/S3-19573-fl-hotel 26/2,748 → 25/2,748; S4/soc-19-2041.00 24/21,632 → 22/21,632; S1/soc-19-1032.00 56/16,754 → 55/16,754.


## Reading

- **always success (1):** soc-25-4031 has 33/33.
- **Near-always:** soc-17-2081, soc-19-4061, S3-18618, soc-19-2043, soc-15-1241 and S3-3508 each pass at least 91%, with 0–1 FAIL in their last 10 rows. Their FAILs come from the broken early builds.
  - soc-19-2043 has the most ERRORs (17). They are infra (`why_class=infra.pane_hung`, plus 3 × `TIMEOUT busy=True 600s`) and are concentrated in the p55z, p55z2, z9k5 and h4 runs. This is a pane-hang hotspot for that case, not an agent failure.
- **seldom success (3):** finbench-170 (18%), consulting-65 (38%) and finbench-169 (48%). These are p54 single-workbook cases of 228k–512k cells.
  - finbench-169 is still failing: 7 of its last 10 rows are FAIL. It has 1 table of 61 columns × 14k rows.
  - consulting-65 and finbench-170 have improved since p55z/t3l (last10 `FFFPPPPPPP` and `FFFFFFPPPP`).
  - supply-chain-123 is borderline at 51%, so it is listed as flaky.
- CIH-04 and CIH-07 (62% and 74%) failed in every build up to z9x and have passed in every run since. They are flaky only historically.
- The success route is the same for all 28 cases:
  1. `ctxcore-officejs.js --summary`
  2. `ctxcore-officejs.js --workbook → runOfficeJs.js` for each sheet
  3. `excel_interact_document` writing the output sheet

## Iters (60)

`d6r2.onx.r1`(a), `onx.r1`, `h4r2.onx.r1`, `h4r3.onx.r1`(a), `k273.onx.r1`(p), `k273.onx.r2`(p), `k273c.onx.r1`, `k273c.onx.r2`, `k273c.onx.r3`, `k273c.onx.r4`, `k4.onx.r1`, `k4.onx.r2`, `k4b.onx.r1`, `k4b.onx.r2`, `p55z.onx.r1`(p), `p55z.onx.r2`, `p55z2.onx.r1`(p), `p55z2.onx.r2`(p), `p55z3.onx.r1`(p), `p55z3.onx.r2`, `t3l.onx.r1`, `t3l.onx.r2`, `z1.onx.r1`, `z1fix.onx.r1`, `z87.onx.r1`, `z87.onx.r2`, `z88.onx.r1`(a), `z89.onx.r1`, `z89.onx.r2`, `z90.onx.r1`, `z90.onx.r2`, `z90z1.onx.r1`(p), `z91.onx.r1`, `z91.onx.r2`, `z92.onx.r1`, `z92.onx.r2`, `z93.onx.r1`, `z93.onx.r2`, `z94.onx.r1`, `z94.onx.r2`, `z95.onx.r1`, `z95.onx.r2`, `z96.onx.r1`, `z96.onx.r2`, `z97.onx.r1`(a), `z97.onx.r2`(a), `z98.onx.r1`(p), `z98.onx.r2`(p), `z98b.onx.r1`, `z98b.onx.r2`, `z98c.onx.r1`(p), `z98c.onx.r2`(p), `z99.onx.r1`(p), `z99.onx.r2`(p), `z9k5.onx.r1`(p), `z9k5.onx.r2`, `z9k6.onx.r1`(p), `z9k6.onx.r2`(p), `z9k7.onx.r1`(p), `z9k7.onx.r2`(p)

(p) = partial, (a) = aborted.

Trace paths for the final officejs, one per case:

- S2/soc-25-4031.00: `/workspace/ssg-sim/pair_t3l_2026-10-11T021720Z/r2/onx/traces/S2__soc-25-4031.00_task-1702_v1-c745cb7b/aserver/4ac1e837-e5ed-416c-88ff-0d9afa775fae/events.jsonl`
- S4/soc-19-4061.00: `/workspace/ssg-sim/pair_t3l_2026-10-11T021720Z/r2/onx/traces/S4__soc-19-4061.00_task-12969_v1-d0948e1f/aserver/c4c35163-92b0-4e32-8057-a0a5be343b4a/events.jsonl`
- S1/soc-17-2081.00: `/workspace/ssg-sim/pair_t3l_2026-10-11T021720Z/r2/onx/traces/S1__soc-17-2081.00_task-1366_v1-408b97ac/aserver/71433a4c-3762-4e5f-89da-0a307ce0d84a/events.jsonl`
- S3/S3-18618-lccr012-2023: `/workspace/ssg-sim/pair_t3l_2026-10-11T021720Z/r2/onx/traces/S3__S3-18618-lccr012-2023-dbc29294/aserver/a4d07b78-7caf-498a-b759-14021190e97a/events.jsonl`
- S4/soc-19-2043.00: `/workspace/ssg-sim/pair_t3l_2026-10-11T021720Z/r2/onx/traces/S4__soc-19-2043.00_task-18618_v3-9b6ff0fa/aserver/7c165f8f-f0f5-4ca7-8e24-9d1d03e44df0/events.jsonl`
- S4/soc-15-1241.00: `/workspace/ssg-sim/pair_t3l_2026-10-11T021720Z/r2/onx/traces/S4__soc-15-1241.00_task-18983_v2-837f1d7b/aserver/a6313bf6-b8da-4cf8-9cfa-227397d006d0/events.jsonl`
- S3/S3-3508-tx-hail-ay2023: `/workspace/ssg-sim/pair_t3l_2026-10-11T021720Z/r2/onx/traces/S3__S3-3508-tx-hail-ay2023-d623b35e/aserver/165bb925-e549-49b9-b788-c515c9536563/events.jsonl`
- S3/S3-7380-fac1050-w44: `/workspace/ssg-sim/pair_t3l_2026-10-11T021720Z/r2/onx/traces/S3__S3-7380-fac1050-w44-4d653549/aserver/d280bb88-01a6-4927-a9cf-464b1223830c/events.jsonl`
- S1/soc-17-2112.01: `/workspace/ssg-sim/pair_t3l_2026-10-11T021720Z/r2/onx/traces/S1__soc-17-2112.01_task-16378_v1-0f64a2e9/aserver/fb5bb003-b80e-4891-a5de-ea8a4fa98232/events.jsonl`
- S4/soc-17-2111.00: `/workspace/ssg-sim/pair_t3l_2026-10-11T021720Z/r2/onx/traces/S4__soc-17-2111.00_task-21880_v2-ded987ac/aserver/f976bbcc-7c2a-4b5e-8acd-d1bd52723b13/events.jsonl`
- S3/S3-21830-seller-de-growing: `/workspace/ssg-sim/pair_t3l_2026-10-11T021720Z/r2/onx/traces/S3__S3-21830-seller-de-growing-67348cab/aserver/85d96970-7a04-4460-a97c-cb603d3f8516/events.jsonl`
- S2/soc-11-9179.01: `/workspace/ssg-sim/pair_t3l_2026-10-11T021720Z/r2/onx/traces/S2__soc-11-9179.01_task-20317_v1-59db1820/aserver/9be0ebba-fbf3-493b-ba0d-bcf6b7bf3361/events.jsonl`
- S2/soc-19-4031.00: `/workspace/ssg-sim/pair_t3l_2026-10-11T021720Z/r2/onx/traces/S2__soc-19-4031.00_task-1538_v1-6b0f6a6b/aserver/642e3648-071d-4df3-9d5e-09fff6a89847/events.jsonl`
- S4/soc-15-2051.02: `/workspace/ssg-sim/pair_t3l_2026-10-11T021720Z/r2/onx/traces/S4__soc-15-2051.02_task-16274_v2-0b416d5d/aserver/eb788adb-7ef0-40c7-8a7d-8e3e3892d111/events.jsonl`
- S3/S3-7371-wtg12-outage: `/workspace/ssg-sim/pair_t3l_2026-10-11T021720Z/r2/onx/traces/S3__S3-7371-wtg12-outage-197883f7/aserver/69477c68-a0a8-41b9-a0c7-d73cc53b723b/events.jsonl`
- S3/S3-19573-fl-hotel: `/workspace/ssg-sim/pair_t3l_2026-10-11T021720Z/r2/onx/traces/S3__S3-19573-fl-hotel-13478b6f/aserver/87c2cce9-38d7-4323-ae08-747a2622e985/events.jsonl`
- S4/soc-19-2041.00: `/workspace/ssg-sim/pair_t3l_2026-10-11T021720Z/r2/onx/traces/S4__soc-19-2041.00_task-1520_v1-25c45aeb/aserver/fb9e16b5-e08a-4685-83a4-454625e90b51/events.jsonl`
- S2/soc-11-9072.00: `/workspace/ssg-sim/pair_t3l_2026-10-11T021720Z/r2/onx/traces/S2__soc-11-9072.00_task-21415_cv-be521f30-b3defa8f/aserver/904d04e8-67d7-4d44-9241-cf68a277d545/events.jsonl`
- S2/soc-13-1023.00: `/workspace/ssg-sim/pair_t3l_2026-10-11T021720Z/r2/onx/traces/S2__soc-13-1023.00_task-1153_cv-cffb8073-78f921c2/aserver/93225de8-5f74-4386-ac45-afe8a919f343/events.jsonl`
- S1/soc-19-1032.00: `/workspace/ssg-sim/pair_t3l_2026-10-11T021720Z/r2/onx/traces/S1__soc-19-1032.00_task-203_v1-39dbbd2b/aserver/b55eabc7-5b89-4c62-872b-05ca9140c625/events.jsonl`
- S2/soc-17-2061.00: `/workspace/ssg-sim/pair_t3l_2026-10-11T021720Z/r2/onx/traces/S2__soc-17-2061.00_task-7393_v1-a8022728/aserver/bcd3f15a-78da-4668-95ed-b3704430b756/events.jsonl`
- S1/soc-43-6014.00: `/workspace/ssg-sim/pair_t3l_2026-10-11T021720Z/r1/onx/traces/S1__soc-43-6014.00_task-20280_v1-e092e1c4/aserver/4fef6260-4d37-4abe-961a-472a63e9f8c2/events.jsonl`
- S1/CIH-07: `/workspace/ssg-sim/pair_t3l_2026-10-11T021720Z/r2/onx/traces/S1__CIH-07-44a4e61a/aserver/bfeea87a-fc40-45b6-9cca-de8d9db46c99/events.jsonl`
- S1/CIH-04: `/workspace/ssg-sim/pair_t3l_2026-10-11T021720Z/r2/onx/traces/S1__CIH-04-a707688a/aserver/156a3779-2849-489b-99d2-e914a89fe4aa/events.jsonl`
- S4/p54-supply-chain-bench-123: `/workspace/ssg-sim/pair_t3l_2026-10-11T021720Z/r2/onx/traces/S4__p54-supply-chain-bench-123-6e65f419/aserver/c57ad82a-d346-48bb-bd29-0b8e047b4be0/events.jsonl`
- S4/p54-finbench-169: `/workspace/ssg-sim/pair_p55z3_2026-10-10T221921Z/r1/onx/traces/S4__p54-finbench-169-dd7e0ec9/aserver/4ec24c9f-f039-47db-801c-21da713b7a58/events.jsonl`
- S4/p54-consulting-bench-65: `/workspace/ssg-sim/pair_t3l_2026-10-11T021720Z/r2/onx/traces/S4__p54-consulting-bench-65-45ad3481/aserver/c7f6c300-4390-4376-a276-4095827c7dc1/events.jsonl`
- S4/p54-finbench-170: `/workspace/ssg-sim/pair_t3l_2026-10-11T021720Z/r2/onx/traces/S4__p54-finbench-170-4176b296/aserver/0c096e41-0baa-43a0-b8d9-c1c26604473c/events.jsonl`

Scripts: c02 `/tmp/h4agg.py` (ledger aggregate) and `/tmp/h4attr.py` (attributes and final route) → `/tmp/h4stats2.json`.

## CIH and p54: where their prg comes from

The CIH and p54 cases have no prg folder in the dataset. The bench builds one at run time:

1. `cihc/z-bench.py` stages the case corpus. CIH goes to `/workspace/.cihc79/corpus/<id>`; p54 uses the case `files/` dir.
2. `prg-silo.sh corpus DIR` symlinks the source files into `<session>/files/prg/<base>-<cksum>`.
3. `bin2md --corpus` then writes `*.prg.jsonl`, `*.prg.md`, `case.prg.db`, `schema.prg.json` and `join.prg.jsonl`. It also does this for a single workbook, producing one table per detected sheet range (`.built` `nodb=0`).

The h4.debug copies of the p54 cases lacked `case.prg.db` because `askbench/cihc/debug-collect.py` skips files over 2 MB (`MAX`, see `SKIPPED`). For finbench-169 it skipped the 2.5 MB db, the 29.5 MB jsonl, the 5.5 MB md and the 6.3 MB `insert.prg.sql`. The build itself was fine.

The table and cell counts above were therefore re-measured on c02 (2026-10-11) from a fresh `prg-silo.sh corpus` build of each source dir:

| case                       | prg OUT (c02)              | src files | tables | cells w/ address |
|----------------------------|----------------------------|-----------|--------|------------------|
| CIH-04                     | /tmp/prg/CIH-04-276036305  | 3         | 3      | 58               |
| CIH-07                     | /tmp/prg/CIH-07-1654170882 | 4         | 4      | 47               |
| p54-finbench-169           | /tmp/prg/files-1305965364  | 1         | 1      | 228,427          |
| p54-finbench-170           | /tmp/prg/files-821745830   | 1         | 2      | 441,087          |
| p54-consulting-bench-65    | /tmp/prg/files-3009866517  | 1         | 2      | 512,290          |
| p54-supply-chain-bench-123 | /tmp/prg/files-1374694841  | 1         | 6      | 411,719          |

The rebuild for supply-chain-123 gives 6 tables and 411,719 cells. The schema.prg.json of the earlier debug copy said 7 and 411,735, so that copy came from an older bin2md build.

## Recent re-category (after the skill and infra fixes)

The all-time table above is weighed down by the broken early builds (h4, z1, z87–z89) and by the z97/z98 overload regression. Recomputed over two recent windows, ERROR still excluded:

- **z90+:** 49 iters (started at or after 2026-10-09T23:17Z). It still contains the z97/z98 regression.
- **z9k5+:** 13 iters (started at or after 2026-10-10T16:38Z): `z9k5.onx.r1`, `z9k5.onx.r2`, `p55z2.onx.r1`, `p55z2.onx.r2`, `z9k6.onx.r1`, `z9k6.onx.r2`, `z90z1.onx.r1`, `z9k7.onx.r2`, `z9k7.onx.r1`, `p55z3.onx.r1`, `p55z3.onx.r2`, `t3l.onx.r1`, `t3l.onx.r2`. This is the current state after the skill and infra fixes (the plan 273 ctxcore skill, the plan 55 p55z route, the plan 90 infra and the t3l wwwrootsdx crash fix). **The categories below use this window.**

| category       | z9k5+ cases | z90+ cases | all-time cases |
|----------------|-------------|------------|----------------|
| always success | **11**      | 4          | 1              |
| random flaky   | **15**      | 22         | 24             |
| seldom success | **2**       | 2          | 3              |

The z9k5+ window totals PASS 270, FAIL 44 (86.0%) and ERROR 29.

| case                          | z9k5+ category     | z9k5+ succ | z9k5+ fail | rate | E  | z9k5+ seq         | z90+ succ/fail | all-time category | tables | cells | db MB | officejs interact files/lines | prg w-js files/bytes | session sid / prg dir |
|-------------------------------|--------------------|------------|------------|------|----|-------------------|----------------|-------------------|---|---|---|---|---|---|
| S4/soc-15-2051.02             | **always success** | 13         | 0          | 100% | 1  | `PPPPPPPPPPPPP`   | 32/5           | random flaky      | 17 | 2148 | 0.1 | 5/200 | 0/0 | `eb788adb` / `files-1198085760` |
| S1/CIH-04                     | **always success** | 13         | 0          | 100% | 0  | `PPPPPPPPPPPPP`   | 30/7           | random flaky      | 3 | 58 | 0.0 | 2/114 | 1/3342 | `156a3779` / `CIH-04-276036305` |
| S2/soc-13-1023.00             | **always success** | 12         | 0          | 100% | 2  | `PPPPPPPPPPPP`    | 25/2           | random flaky      | 12 | 910 | 0.2 | 1/45 | 0/0 | `93225de8` / `files-2930375850` |
| S3/S3-7380-fac1050-w44        | **always success** | 13         | 0          | 100% | 1  | `PPPPPPPPPPPPP`   | 27/2           | random flaky      | 23 | 3032 | 8.1 | 2/92 | 0/0 | `d280bb88` / `files-3543584602` |
| S2/soc-17-2061.00             | **always success** | 12         | 0          | 100% | 1  | `PPPPPPPPPPPP`    | 32/9           | random flaky      | 189 | 5658 | 1.2 | 4/118 | 0/0 | `bcd3f15a` / `files-731148625` |
| S3/S3-18618-lccr012-2023      | **always success** | 8          | 0          | 100% | 1  | `PPPPPPPP`        | 24/0           | random flaky      | 25 | 46310 | 19.9 | 2/44 | 1/1095 | `a4d07b78` / `files-3307165597` |
| S3/S3-3508-tx-hail-ay2023     | **always success** | 9          | 0          | 100% | 0  | `PPPPPPPPP`       | 24/1           | random flaky      | 26 | 17648 | 6.9 | 2/27 | 0/0 | `165bb925` / `files-2594126283` |
| S4/soc-17-2111.00             | **always success** | 9          | 0          | 100% | 0  | `PPPPPPPPP`       | 26/0           | random flaky      | 16 | 1630 | 0.1 | 1/14 | 1/65178 | `f976bbcc` / `files-2423845441` |
| S4/soc-19-4061.00             | **always success** | 9          | 0          | 100% | 0  | `PPPPPPPPP`       | 31/0           | random flaky      | 23 | 3884 | 0.2 | 7/166 | 0/0 | `c4c35163` / `files-2959181165` |
| S1/soc-17-2081.00             | **always success** | 9          | 0          | 100% | 2  | `PPPPPPPPP`       | 24/1           | random flaky      | 44 | 11495 | 0.4 | 2/105 | 0/0 | `71433a4c` / `files-1459678471` |
| S2/soc-25-4031.00             | **always success** | 8          | 0          | 100% | 2  | `PPPPPPPP`        | 24/0           | always success    | 53 | 3330 | 0.3 | 1/62 | 0/0 | `4ac1e837` / `files-3930027343` |
| S1/soc-43-6014.00             | **random flaky**   | 12         | 1          | 92%  | 2  | `PPPPPPPPPPPPF`   | 30/9           | random flaky      | 5 | 296 | 0.0 | 4/151 | 0/0 | `202770d7` / `files-387489788` |
| S3/S3-21830-seller-de-growing | **random flaky**   | 12         | 1          | 92%  | 1  | `PPPPPPPPPPPFP`   | 29/4           | random flaky      | 16 | 48743 | 13.5 | 2/47 | 1/899 | `85d96970` / `files-1857850347` |
| S4/soc-15-1241.00             | **random flaky**   | 11         | 1          | 92%  | 0  | `FPPPPPPPPPPP`    | 28/1           | random flaky      | 33 | 2444 | 0.2 | 1/16 | 0/0 | `a6313bf6` / `files-3872337717` |
| S1/soc-17-2112.01             | **random flaky**   | 10         | 1          | 91%  | 0  | `PFPPPPPPPPP`     | 26/1           | random flaky      | 43 | 3529 | 0.2 | 4/128 | 0/0 | `fb5bb003` / `files-4035334806` |
| S2/soc-19-4031.00             | **random flaky**   | 9          | 1          | 90%  | 1  | `PPFPPPPPPP`      | 27/1           | random flaky      | 24 | 2443 | 0.2 | 1/69 | 0/0 | `642e3648` / `files-3133655672` |
| S3/S3-19573-fl-hotel          | **random flaky**   | 9          | 1          | 90%  | 1  | `PPFPPPPPPP`      | 25/1           | random flaky      | 25 | 2748 | 24.2 | 1/44 | 0/0 | `87c2cce9` / `files-2077817505` |
| S4/soc-19-2041.00             | **random flaky**   | 8          | 1          | 89%  | 1  | `PPPPPPFPP`       | 24/1           | random flaky      | 22 | 21632 | 0.3 | 5/196 | 0/0 | `fb9e16b5` / `files-4203380758` |
| S1/CIH-07                     | **random flaky**   | 13         | 2          | 87%  | 0  | `PPFPFPPPPPPPPPP` | 31/4           | random flaky      | 4 | 47 | 0.0 | 2/104 | 1/1914 | `bfeea87a` / `CIH-07-1654170882` |
| S1/soc-19-1032.00             | **random flaky**   | 11         | 2          | 85%  | 0  | `PPFPFPPPPPPPP`   | 27/2           | random flaky      | 55 | 16754 | 0.3 | 3/171 | 0/0 | `b55eabc7` / `files-1517275276` |
| S2/soc-11-9179.01             | **random flaky**   | 9          | 2          | 82%  | 0  | `FPFPPPPPPPP`     | 25/2           | random flaky      | 17 | 2106 | 0.1 | 1/56 | 0/0 | `9be0ebba` / `files-4131734793` |
| S3/S3-7371-wtg12-outage       | **random flaky**   | 9          | 2          | 82%  | 0  | `FPFPPPPPPPP`     | 27/2           | random flaky      | 9 | 413 | 16.3 | 1/8 | 1/820 | `69477c68` / `files-3479285027` |
| S4/soc-19-2043.00             | **random flaky**   | 7          | 2          | 78%  | 11 | `FFPPPPPPP`       | 21/2           | random flaky      | 25 | 46310 | 19.9 | 6/199 | 0/0 | `7c165f8f` / `files-3307165597` |
| S2/soc-11-9072.00             | **random flaky**   | 10         | 3          | 77%  | 0  | `FFFPPPPPPPPPP`   | 26/3           | random flaky      | 45 | 8763 | 0.6 | 2/61 | 0/0 | `904d04e8` / `files-1909598685` |
| S4/p54-consulting-bench-65    | **random flaky**   | 9          | 4          | 69%  | 0  | `PPFFFFPPPPPPP`   | 17/22          | seldom success    | 2 | 512290 | 5.1 | 4/312 | 2/11705 | `c7f6c300` / `files-1669460086` |
| S4/p54-supply-chain-bench-123 | **random flaky**   | 8          | 5          | 62%  | 0  | `PPFFFPPPFFPPP`   | 22/15          | random flaky      | 6 | 411719 | 8.3 | 4/387 | 0/0 | `c57ad82a` / `files-4114872386` |
| S4/p54-finbench-170           | **seldom success** | 4          | 5          | 44%  | 1  | `FFFFFPPPP`       | 7/26           | seldom success    | 2 | 441087 | 12.3 | 6/265 | 2/10560 | `0c096e41` / `files-2668771752` |
| S4/p54-finbench-169           | **seldom success** | 4          | 10         | 29%  | 1  | `PFFFPFFFFPPFFF`  | 21/17          | seldom success    | 1 | 228427 | 2.5 | 1/31 | 2/12159 | `a9bf4d85` / `files-1305965364` |

**Reading**

- **always success (11):** S4/soc-15-2051.02, S1/CIH-04, S2/soc-13-1023.00, S3/S3-7380-fac1050-w44, S2/soc-17-2061.00, S3/S3-18618-lccr012-2023, S3/S3-3508-tx-hail-ay2023, S4/soc-17-2111.00, S4/soc-19-4061.00, S1/soc-17-2081.00, S2/soc-25-4031.00.
  - CIH-04 (13/0), soc-17-2061 (12/0) and soc-15-2051 (13/0) moved from flaky to always: they have not failed since the fixes.
- **random flaky (15):** 13 of these have 1 to 3 FAILs in 9–14 runs (77–96%).
  - **Real p54 flakes:** supply-chain-123 (8/5) and consulting-65 (9/4). consulting-65 has passed its last 7 runs.
  - **Error hotspot:** soc-19-2043 still carries E=11 of `infra.pane_hung` in this window. That is a lane-hang problem, not an answer problem.
- **seldom success (2):** p54-finbench-169 (4/10, still regressing: last 3 rows FFF) and p54-finbench-170 (4/5, but its last 4 rows are PPPP, so it is improving).
  - Both are single-workbook, single-sheet cases of 228k and 441k cells: the size where one SQL plus OfficeJS round-trip has to be exact on the first try.

**Hardness indicator (2026-10-11, n=28, z9k5+ rate):** Spearman rank correlation of each column with the pass rate:
cells -0.40 (Pearson -0.73), is-p54 -0.63 (Pearson -0.84), tables +0.35, db MB -0.29, interact lines -0.24.
Among the 24 non-p54 cases, every one is |rho| <= 0.12. Cell count only predicts the rate because of a step:
the p54 cases have 228k–512k cells in 1–6 tables (cells/table 70k–441k), while the other cases have at most
48.7k cells and at most ~3k cells/table. Below the step, failures are flaky noise, not size.

### Paths per case (t3l.onx.r2, the newest iter)

Metrics in the new columns come from the t3l.onx.r2 run of each case (the newest iter; all 28 sessions are live on c02).
- **tables** = sqlite tables in `case.prg.db` excluding `_*`/`sqlite_*`; **cells** = `k=="cell"` rows with an address `a` in `*.prg.jsonl`.
- **officejs interact** = each `excel_interact_document` `program` from the trace `events.jsonl`, dumped one file per call; lines are the total line count.
- **prg w-js** = the prg ask OfficeJS writers `ask/<qid>/officejs/w-NNN.js` (minified one-liners, so bytes not lines).
- **dbg folder** = c02 `/workspace/h4.prgdb/t3l.onx.r2/<case>/` holds `case.prg.db`, `schema.prg.json`, `.built`, `SOURCE` and `officejs/` (`interact-NN.js`, `prg-<qid>.w-NNN.js`). Not committed (139 MB); plan 92 moves the commit path to LFS.
- **askbench db** = `askbench-eval/h4.debug/t3l.onx.r2/<case>/prg/<dir>/case.prg.db`. debug-collect keeps FAIL/ERROR rows only, so PASS rows have none; >2 MB dbs were SKIPPED until plan 92.

| case | session prg path (c02) | dbg folder (c02) | askbench h4.debug db |
|---|---|---|---|
| S4/soc-15-2051.02 | `/root/.officeagent-on/copilot/session-state/eb788adb-7ef0-40c7-8a7d-8e3e3892d111/files/prg/files-1198085760/` | `/workspace/h4.prgdb/t3l.onx.r2/S4__soc-15-2051.02_task-16274_v2/` | none (PASS row) |
| S1/CIH-04 | `/root/.officeagent-on/copilot/session-state/156a3779-2849-489b-99d2-e914a89fe4aa/files/prg/CIH-04-276036305/` | `/workspace/h4.prgdb/t3l.onx.r2/S1__CIH-04/` | none (PASS row) |
| S2/soc-13-1023.00 | `/root/.officeagent-on/copilot/session-state/93225de8-5f74-4386-ac45-afe8a919f343/files/prg/files-2930375850/` | `/workspace/h4.prgdb/t3l.onx.r2/S2__soc-13-1023.00_task-1153_cv-cffb8073/` | none (PASS row) |
| S3/S3-7380-fac1050-w44 | `/root/.officeagent-on/copilot/session-state/d280bb88-01a6-4927-a9cf-464b1223830c/files/prg/files-3543584602/` | `/workspace/h4.prgdb/t3l.onx.r2/S3__S3-7380-fac1050-w44/` | none (PASS row) |
| S2/soc-17-2061.00 | `/root/.officeagent-on/copilot/session-state/bcd3f15a-78da-4668-95ed-b3704430b756/files/prg/files-731148625/` | `/workspace/h4.prgdb/t3l.onx.r2/S2__soc-17-2061.00_task-7393_v1/` | none (PASS row) |
| S3/S3-18618-lccr012-2023 | `/root/.officeagent-on/copilot/session-state/a4d07b78-7caf-498a-b759-14021190e97a/files/prg/files-3307165597/` | `/workspace/h4.prgdb/t3l.onx.r2/S3__S3-18618-lccr012-2023/` | none (PASS row) |
| S3/S3-3508-tx-hail-ay2023 | `/root/.officeagent-on/copilot/session-state/165bb925-e549-49b9-b788-c515c9536563/files/prg/files-2594126283/` | `/workspace/h4.prgdb/t3l.onx.r2/S3__S3-3508-tx-hail-ay2023/` | none (PASS row) |
| S4/soc-17-2111.00 | `/root/.officeagent-on/copilot/session-state/f976bbcc-7c2a-4b5e-8acd-d1bd52723b13/files/prg/files-2423845441/` | `/workspace/h4.prgdb/t3l.onx.r2/S4__soc-17-2111.00_task-21880_v2/` | none (PASS row) |
| S4/soc-19-4061.00 | `/root/.officeagent-on/copilot/session-state/c4c35163-92b0-4e32-8057-a0a5be343b4a/files/prg/files-2959181165/` | `/workspace/h4.prgdb/t3l.onx.r2/S4__soc-19-4061.00_task-12969_v1/` | none (PASS row) |
| S1/soc-17-2081.00 | `/root/.officeagent-on/copilot/session-state/71433a4c-3762-4e5f-89da-0a307ce0d84a/files/prg/files-1459678471/` | `/workspace/h4.prgdb/t3l.onx.r2/S1__soc-17-2081.00_task-1366_v1/` | none (PASS row) |
| S2/soc-25-4031.00 | `/root/.officeagent-on/copilot/session-state/4ac1e837-e5ed-416c-88ff-0d9afa775fae/files/prg/files-3930027343/` | `/workspace/h4.prgdb/t3l.onx.r2/S2__soc-25-4031.00_task-1702_v1/` | none (PASS row) |
| S1/soc-43-6014.00 | `/root/.officeagent-on/copilot/session-state/202770d7-5c41-43f0-aaf6-230e2e46fd5c/files/prg/files-387489788/` | `/workspace/h4.prgdb/t3l.onx.r2/S1__soc-43-6014.00_task-20280_v1/` | `h4.debug/t3l.onx.r2/S1__soc-43-6014.00_task-20280_v1/prg/files-387489788/case.prg.db` |
| S3/S3-21830-seller-de-growing | `/root/.officeagent-on/copilot/session-state/85d96970-7a04-4460-a97c-cb603d3f8516/files/prg/files-1857850347/` | `/workspace/h4.prgdb/t3l.onx.r2/S3__S3-21830-seller-de-growing/` | none (PASS row) |
| S4/soc-15-1241.00 | `/root/.officeagent-on/copilot/session-state/a6313bf6-b8da-4cf8-9cfa-227397d006d0/files/prg/files-3872337717/` | `/workspace/h4.prgdb/t3l.onx.r2/S4__soc-15-1241.00_task-18983_v2/` | none (PASS row) |
| S1/soc-17-2112.01 | `/root/.officeagent-on/copilot/session-state/fb5bb003-b80e-4891-a5de-ea8a4fa98232/files/prg/files-4035334806/` | `/workspace/h4.prgdb/t3l.onx.r2/S1__soc-17-2112.01_task-16378_v1/` | none (PASS row) |
| S2/soc-19-4031.00 | `/root/.officeagent-on/copilot/session-state/642e3648-071d-4df3-9d5e-09fff6a89847/files/prg/files-3133655672/` | `/workspace/h4.prgdb/t3l.onx.r2/S2__soc-19-4031.00_task-1538_v1/` | none (PASS row) |
| S3/S3-19573-fl-hotel | `/root/.officeagent-on/copilot/session-state/87c2cce9-38d7-4323-ae08-747a2622e985/files/prg/files-2077817505/` | `/workspace/h4.prgdb/t3l.onx.r2/S3__S3-19573-fl-hotel/` | none (PASS row) |
| S4/soc-19-2041.00 | `/root/.officeagent-on/copilot/session-state/fb9e16b5-e08a-4685-83a4-454625e90b51/files/prg/files-4203380758/` | `/workspace/h4.prgdb/t3l.onx.r2/S4__soc-19-2041.00_task-1520_v1/` | none (PASS row) |
| S1/CIH-07 | `/root/.officeagent-on/copilot/session-state/bfeea87a-fc40-45b6-9cca-de8d9db46c99/files/prg/CIH-07-1654170882/` | `/workspace/h4.prgdb/t3l.onx.r2/S1__CIH-07/` | none (PASS row) |
| S1/soc-19-1032.00 | `/root/.officeagent-on/copilot/session-state/b55eabc7-5b89-4c62-872b-05ca9140c625/files/prg/files-1517275276/` | `/workspace/h4.prgdb/t3l.onx.r2/S1__soc-19-1032.00_task-203_v1/` | none (PASS row) |
| S2/soc-11-9179.01 | `/root/.officeagent-on/copilot/session-state/9be0ebba-fbf3-493b-ba0d-bcf6b7bf3361/files/prg/files-4131734793/` | `/workspace/h4.prgdb/t3l.onx.r2/S2__soc-11-9179.01_task-20317_v1/` | none (PASS row) |
| S3/S3-7371-wtg12-outage | `/root/.officeagent-on/copilot/session-state/69477c68-a0a8-41b9-a0c7-d73cc53b723b/files/prg/files-3479285027/` | `/workspace/h4.prgdb/t3l.onx.r2/S3__S3-7371-wtg12-outage/` | none (PASS row) |
| S4/soc-19-2043.00 | `/root/.officeagent-on/copilot/session-state/7c165f8f-f0f5-4ca7-8e24-9d1d03e44df0/files/prg/files-3307165597/` | `/workspace/h4.prgdb/t3l.onx.r2/S4__soc-19-2043.00_task-18618_v3/` | none (PASS row) |
| S2/soc-11-9072.00 | `/root/.officeagent-on/copilot/session-state/904d04e8-67d7-4d44-9241-cf68a277d545/files/prg/files-1909598685/` | `/workspace/h4.prgdb/t3l.onx.r2/S2__soc-11-9072.00_task-21415_cv-be521f30/` | none (PASS row) |
| S4/p54-consulting-bench-65 | `/root/.officeagent-on/copilot/session-state/c7f6c300-4390-4376-a276-4095827c7dc1/files/prg/files-1669460086/` | `/workspace/h4.prgdb/t3l.onx.r2/S4__p54-consulting-bench-65/` | none (PASS row) |
| S4/p54-supply-chain-bench-123 | `/root/.officeagent-on/copilot/session-state/c57ad82a-d346-48bb-bd29-0b8e047b4be0/files/prg/files-4114872386/` | `/workspace/h4.prgdb/t3l.onx.r2/S4__p54-supply-chain-bench-123/` | none (PASS row) |
| S4/p54-finbench-170 | `/root/.officeagent-on/copilot/session-state/0c096e41-0baa-43a0-b8d9-c1c26604473c/files/prg/files-2668771752/` | `/workspace/h4.prgdb/t3l.onx.r2/S4__p54-finbench-170/` | none (PASS row) |
| S4/p54-finbench-169 | `/root/.officeagent-on/copilot/session-state/a9bf4d85-b66e-45d1-99a7-a64fb385f5a1/files/prg/files-1305965364/` | `/workspace/h4.prgdb/t3l.onx.r2/S4__p54-finbench-169/` | SKIPPED >2M: `h4.debug/t3l.onx.r2/S4__p54-finbench-169` |

Data: c02 `/tmp/h4recent.json`, the same ledgers filtered by `meta.json started_utc`.

### Hardness indicator rank table (z9k5+ pass rate, t3l.onx.r2 metrics)

Rank by |Spearman rho| against the per-case z9k5+ pass rate (succ/(succ+fail)). n=28 for all cases, n=24 without p54. Negative = more of it, lower pass rate.

| rank | indicator                       | Spearman (n=28) | Pearson (n=28) | Spearman non-p54 (n=24) |
|------|---------------------------------|-----------------|----------------|-------------------------|
| 1    | is p54 (0/1)                    | -0.63           | -0.84          | n/a                     |
| 2    | cells per table                 | -0.43           | -0.81          | -0.08                   |
| 3    | cells                           | -0.40           | -0.73          | -0.03                   |
| 4    | tables                          | +0.35           | +0.30          | -0.01                   |
| 5    | prg w-js files                  | -0.29           | -0.60          | +0.06                   |
| 6    | db MB                           | -0.29           | -0.16          | -0.12                   |
| 7    | officejs interact lines         | -0.24           | -0.35          | -0.06                   |
| 8    | prg w-js bytes                  | -0.22           | -0.07          | +0.11                   |
| 9    | officejs interact files (calls) | -0.09           | -0.14          | +0.03                   |

- Cells are a step, not a slope: non-p54 max 48,743 cells (<= ~3k cells/table), p54 min 228,427 cells (70k–441k cells/table).
  - Plan 93 correction: on the agent's live corpus (the full microcosmo case dir), the largest non-p54 workbook sheet is S3-21830 at 60,333 cells, and 7 non-p54 cases hold CSV tables of 321k–1.49M cells. The plan 93 gate therefore counts workbook sheets only, with PRG_BIGTABLE_CELLS=100000 (see 93.z.e2e.md).
- Inside non-p54, no indicator passes |rho| 0.2; failures there are flaky noise, not size.
- Inside p54 (n=4), size does not rank either: finbench-169 is the smallest (228k) and worst (29%), consulting-65 the largest (512k) at 69%.

### Case sources vs CopilotDatasets branch (measured 2026-10-11, c05 main 6a09045c90 / c02 users/cih/cdhard fa491f80dc)

| group        | n  | source                                                                                                                                                                    | depends on CD branch?                                         |
|--------------|----|---------------------------------------------------------------------------------------------------------------------------------------------------------------------------|---------------------------------------------------------------|
| S1 CIH-04/07 | 2  | `/workspace/datasets/Context_Intelligence_Harness_Eval_Set_-_10_Cases/inputs` (sql-score.py falls back to CD `test/cihc-24/files/cih` only if this folder is missing)     | only when the CIH folder is absent                            |
| soc + S3     | 22 | `/workspace/datasets/microcosmo/crossapp-cases-1224/cases/<id>` (1224 dirs on c05 and c02)                                                                                | no                                                            |
| S4 p54       | 4  | CD `shared-tests/test/{finbench/finbench.json, supply-chain-bench/dataset2.json, consulting-bench/dataset.json}` + `data/<workbook>` via OA `ctxcore54/caseset.py --emit` | no: same json + workbooks (1.5–3.6 MB) on `main` and `cdhard` |

`meta.json cd_sha` records the checked-out CD HEAD; it does not select cases. Only `users/cih/cdhard` has `test/cihc-24` (c05 lacks the branch).
`ssg_agent debug/heads.py:43` expects `users/cih/cihc-24` while c02 runs `cdhard`: a head-report mismatch, not a case-availability gap.

### Central case store: CD `users/cih/cihc-28` (2026-10-11)

- **Branch:** CopilotDatasets `users/cih/cihc-28` @16f94f4048, the same commit as `users/cih/h4-28`. Ancestry: main ← cihc-24 (7c4a494a64) ← h4-28.
- **Suite:** `evaluation/excel-copilot/suites/shared-tests/test/h4-28/`
  - `h4-28.json` has 28 tests (`S<n>.<case>.q1`).
  - `cases/S1..S4/<case>/{case.json,gold.json}`.
  - Inputs are in `files/{cih,mc,askbench}`, 293 files, 201 of them in LFS.
  - Every workbook, groundingFile, gold_file and gt path is relative (`./files/...`) and resolves (0 missing).
- **Why one branch:** the cases came from 3 sources: the CIH-10 set, microcosmo crossapp-cases-1224, and CD shared-tests p54. On cihc-28 all 28 cases sit in one tree. `files/cih` is identical to the cihc-24 copy, so the `sql-score.py cih()` fallback still resolves.
- **Fleet switch:** `git checkout -B users/cih/cihc-28 origin/users/cih/cihc-28 && git lfs pull -I h4-28/**`. Every box listed below verified with ptr=0 and n=28.

| state                   | boxes                                                                                                                   |
|-------------------------|-------------------------------------------------------------------------------------------------------------------------|
| switched to cihc-28     | c00 c01 c02 c03 c04 c05 c06 c07 c08 c09 c10 c11 c12 c13 c15 c17 helix cj00 cj01 cj02 cj03 cj04 cj05 cj06 cj07 cj09 cj10 |
| left on cdhard (mining) | c16: plan 01 ORCH, latest cdhard commit 1a8c7b0a92. cj08: dirty working tree                                            |
| unreachable             | c14                                                                                                                     |

- `ssg_agent .github/skills/ssg-sim/debug/heads.py` now expects `users/cih/cihc-28` as the CD eval branch.
- cluster `askbench/cihc/z-bench.py` now reads `CIHC_CASES` (default: its own `S[1-4]` dir) and resolves `./` paths against the suite root.
  - Using the CD h4-28 tree it loads 24 cases: the 28 minus the 4 p54 ones, which OA cihc-bench grades.
  - None of their paths are missing, and query/phase/addr/join_files match the cluster copies.
  - Run: `CIHC_CASES=/workspace/datasets/CopilotDatasets/evaluation/excel-copilot/suites/shared-tests/test/h4-28/cases z-bench.py ...`

## Plan 93 p54 before/after (gated big-table route, PRG_BIGTABLE_CELLS=100000)

Route: cluster c2692ec (prg-ask FILL MAP + sqlite-route line, one workbook-sheet gate) and OA 7df82a1 (ctxcore hand_build hint, same gate).
Before = z9k5+ window (table above). After = plan 93 Z.1: 6 fresh pair runs per case, one case per box, tag 93z, cluster 940a99c + OA 0d955e7890. Source: [93.z.e2e.md](93.z.e2e.md) @19d4e5b. Every leg logged bigtable=1.

| case                          | before succ/fail | before rate | before category    | after succ/fail | after rate | succ > fail |
|-------------------------------|------------------|-------------|--------------------|-----------------|------------|-------------|
| S4/p54-finbench-170           | 4/5              | 44%         | seldom success     | 5/1             | 83%        | yes (was no) |
| S4/p54-finbench-169           | 4/10             | 29%         | seldom success     | 5/1 (+1 E)      | 83%        | yes (was no; 93 A.1 0/7) |
| S4/p54-consulting-bench-65    | 9/4              | 69%         | random flaky       | 4/2             | 67%        | yes         |
| S4/p54-supply-chain-bench-123 | 8/5              | 62%         | random flaky       | 4/2             | 67%        | yes         |
| total p54                     | 25/24            | 51%         |                    | 18/6            | 75%        |             |

Notes:
- 170 needed no route change. Its earlier FAILs were stale pre-C.5 gold (93 B1); with the C.5 gold it regrades as PASS.
- Non-p54 regression (plan 93 Z.2 recheck @100k, @1f12a8f): 23/24 PASS against a bar of ≥ 22 (baselines t3l r2 23/24, z95 r1 24/24). The one FAIL is S2/7393, a known-flaky grade with bigtable=0. bigtable=0 on 24/24 non-p54 cases, including S3-21830.
- p54 control: bigtable=1 on 4/4. ask-bigtable.test.sh: 28 pass, 0 fail. Z.2b: bin2md 9d7e5d1 rebuild gives 28/28 identical dbs vs pre-93.
