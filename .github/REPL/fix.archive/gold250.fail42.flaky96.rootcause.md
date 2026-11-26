# gold250: 42 FAIL root causes + 96 flaky triage (plan 75 K5)

Date 2026-10-05, session c08_75_1eee3a. Bench `askbench-eval/sets/gold250.jsonl`. Best run 208/250 (83.2%), target 225 (90%).
Sources: 18 gold iterations with at least 245 rows (`gold.*/shard.*/ledger.jsonl`). "Recent" means the 8 runs on current code: k_assemble, k_family, k_sibling and master, r1 and r2 each.

## TL;DR — why we are stuck at 83.2

1. **Noise is about as large as any single fix.** Same-code run pairs flip 101 verdicts over 61 rows. Run-to-run spread is about ±14 rows, so a +3 gate on a single run is mostly noise.
2. **Expected PASS on current code is about 206/run, not 208.**
   - 135 rows always pass.
   - 33 rows never fail on recent code.
   - 82 rows are hard or flaky; they contribute about 37.8 expected PASS per run.
   - So 208 was a good draw.
3. **Most of the residue is one failure mode: a single-source file drop.** One gold file gets 0 recall: a partner xlsx/doc, a raw csv export, or the wrong near-copy. This covers 69 of the 138 unique fail rows, the 42 hard plus the 96 flaky.
4. **9 hard FAILs are grader-suspect.** In each, `join.files` lists a file that the gold answer_sql never reads. These rows cannot pass.

## Ranked levers (the path to 225)

| rank | lever | rows | expected +PASS/run | cost | owner |
|---|---|---|---|---|---|
| 1 | **G grader/gold fix**: `join.files` := files read by answer_sql (or the grader only checks those) | 9 hard + 3 flaky | +7..9 | small (needs ORCH/user OK to edit gold) | gold owner |
| 2 | **A partner add**: builder adds a keyed partner from LINKS when the plan has 1 file and the question names a fact not in its headers | 16 hard + 19 flaky (10.0 lost/run) | +5..8 | medium (K2 hint-only EXHAUSTED; this must happen in the builder, not as a hint) | prg-ask.sh |
| 3 | **raw-export rule**: prefer `X.csv/tsv` over the `X_paste` tab in a workbook that copied it | 4 hard + 10 flaky (4.1 lost/run) | +2..3 | small (SKILL.md rule + plan-replay) | SKILL.md |
| 4 | **C over-pick cap**: cite only keyed tables; drop unkeyed extras and copies | 7 hard + 17 flaky unrelated (5.1 lost/run) | +3 | medium | prg-ask.sh |
| 5 | **B sibling tie-break**: deterministic pick among near-copies (K1/K3 landed partially) | 9 hard + 6 flaky (3.1 lost/run) | +2 | medium; 2-3 rows are gold-arbitrary | prg-ask.sh |
| 6 | **ERROR**: raise prg-ask timeout from 150 s, retry once on ERROR | 8 flaky (1.6 lost/run, 13 instances recent, 31 total) | +1.5 | trivial | gold-bench.sh |
| 7 | **gate hygiene**: gate on the mean of 2-3 runs on pinned boxes; per-box pass rate ranges from .746 (cj01) to .848 (WI1L1) | n/a | 0 (stops false landings and false reverts) | trivial | plan 75 K rules |
| 8 | D filter on status instead of key | 1 | +1 | small | SKILL.md |

Sum of the realistic mid-points: 206 + 8 + 6 + 2 + 3 + 2 + 1.5 ≈ **228**. 225 is reachable, but only with lever 1. Without it the ceiling is about 220.

## The 42 hard FAILs (0 recent PASS unless shown), by category

Categories:
- **G**: grader-suspect gold.
- **A**: partner or raw export never picked.
- **B**: sibling or decoy copy picked.
- **C**: over-pick, graded unrelated.
- **D**: filter.

Counts: G 9, A 16, B 9, C 7, D 1.

| case/q | qclass | pass/18 | fail/8 recent | cat | root cause | fix |
|---|---|---|---|---|---|---|
| t15458cv/c1 | negative | 7 | 5 | G | MLOAD_BOL_20250307 in files; 3/9 question, answer_sql reads only the 3/9 file | drop 0307 file |
| t994v2/c1 | negative | 5 | 5 | G | gold SQL reads ui_claims_tracker (not in files); turnover_analysis listed but unused | files := tables of answer_sql |
| t15458cv/c3 | agg | 1 | 7 | G | same as c1 | drop 0307 file |
| t10707v1/c2 | agg | 0 | 8 | G | gold join.files lists bytemark_scan_detail csv; answer_sql never reads it | drop file from join.files |
| t21315cv/c1 | negative | 0 | 8 | G | ns_tbdetail csv in files, unused by answer_sql | drop file |
| t3501v3/c1 | negative | 0 | 8 | G | ceded_mortality summary in files, unused; agent also read v2+v3 beside v4 | drop file; then B |
| t796v1/c3 | agg | 0 | 8 | G | monthly_totals fy24 in files, unused | drop file |
| t9230v2/c2 | negative | 0 | 8 | G | panola runsheet in files; question names only Bellfort | drop file |
| t9698v2/c2 | agg | 0 | 8 | G | pos_ohiovalley in files, unused | drop file |
| t7383v1/c2 | multi-file | 12 | 3 | A | flows_A csv missed | partner add |
| t20952cv/c2 | multi-file | 10 | 1 | A | lane_crosswalk missed | partner add on facility key |
| t9514v2/c3 | norm-join | 9 | 3 | A | hrs_bal_export csv missed; 51 EVS schedule tabs picked | table cap + prefer raw export |
| t21829v2/c1 | negative | 8 | 4 | A | backtest_export csv missed | prefer raw export |
| t4676v2/c1 | negative | 8 | 5 | A | over-3000 redemption log missed (check question: both sides) | negative two-side rule enforce in builder |
| t22895v2/c2 | multi-file | 4 | 4 | A | obs conversions check missed | partner add |
| t5255v2/c3 | agg | 4 | 4 | A | used szrenrl_paste xlsx tab instead of SZRENRL csv | prefer raw export |
| t15428v1/c2 | xtype | 3 | 6 | A | QC_Trend_Master cpk table missed | partner add on lot/month key |
| t1265v2/c1 | multi-file | 2 | 6 | A | PHG SOV missed; decoy patel_hospitality_sov_ironwood picked | partner add on entity key; decoy filter |
| t11375v3/c1 | negative | 1 | 7 | A | MPS master (rev G) never added | builder keyed partner add on job id |
| t1520v1/c3 | agg | 1 | 7 | A | AWQMS csv picked, working xlsx edd_paste missed (arguable) | audit gold |
| t1265v2/c2 | negative | 0 | 8 | A | UW4402 missed (same decoy) | as c1 |
| t17721v3/c2 | agg | 0 | 8 | A | took selfsm_paste xlsx tabs instead of raw hsmetrics tsv + selfSM | prefer raw export over *_paste tab |
| t17v4/c3 | agg | 0 | 8 | A | Sales to Quota branchroll missed | partner add |
| t19559cv/c3 | agg | 0 | 8 | A | tuition tracker missed ("division of each attendee") | partner add on attendee name |
| t8585v2/c3 | norm-join | 0 | 8 | A | OUTBOUND LOADPLAN csv missed | partner add |
| t3565v3/c2 | join | 12 | 3 | B | picked v5 SENT, question implies v7 JT working | prefer highest version / "working" when no SENT cue |
| t2690v1/c2 | multi-file | 2 | 6 | B | needs KM file AND its - Copy | K3 47f6090 replay fixed |
| t5986v2/c3 | agg | 2 | 6 | B | desktop_7qk2 copy of gradebook csv picked | prefer canonical export name over desktop_ copy |
| t17660v2/c1 | multi-file | 1 | 8 | B | decoy q3_territory_plan_lakeland_ortiz over TP_Q2_Ortiz zip_ranking | prefer file whose owner/territory matches question key |
| t20328v1/c1 | negative | 1 | 8 | B | picked copy_of_monthly_search_report instead of original | K1 copycut 0d0727c should drop; verify |
| t10624v2/c1 | negative | 0 | 8 | B | PPR LOG in original and "- Copy"; gold wants Copy, agent read original | tie-break: edited copy whose rows differ wins; or gold-arbitrary audit |
| t12877cv/c1 | negative | 0 | 8 | B | picked unreconciled_jb_2023_1 + 2024_jb_edits, not unreconciled_jb_2023 | prefer un-suffixed original when question has no edit cue |
| t16126v2/c2 | multi-file | 0 | 8 | B | needs FINAL and FINAL (2); near-copy rule kept one | keep both when question compares versions (K3 47f6090 partial) |
| t16126v2/c3 | agg | 0 | 8 | B | picked FINAL, gold FINAL (2) | gold-arbitrary audit |
| t2931v2/c2 | multi-file | 9 | 4 | C | extra meter update working file | cap unkeyed extras |
| t8592v2/c2 | agg | 6 | 7 | C | extra MDC1201 timesheet | cap unkeyed extras |
| t1000cv/c1 | negative | 3 | 6 | C | all gold picked + forecast_master_v4_jt and pptx -> unrelated first cell | cite only keyed tables; cap unkeyed extras |
| t3511v2/c2 | multi-file | 2 | 8 | C | extra 2023-10-05 MYGA rates file | date-scope filter on file family |
| t19044cv/c2 | multi-file | 0 | 8 | C | extra sorted_by_judge copy | copycut |
| t3523v2/c1 | negative | 0 | 8 | C | extra qc_errors.csv | cap unkeyed extras |
| t9245cv/c3 | norm-join | 0 | 8 | C | extra KL Nov 6 MY COLS copy | copycut |
| t21281cv/c1 | negative | 0 | 8 | D | miss j5: WO-4202 row (WO DATA A5) filtered out | WHERE on key, not on status |

## The 96 flaky rows (1..17 PASS of 18)

Family is the dominant FAIL mode of each row. "Lost/run" is the expected FAIL per run on recent code.

| family | rows (all 18) | rows still failing recent | lost/run recent | detail |
|---|---|---|---|---|
| drop: partner xlsx/doc | 28 | 19 | 10.0 | lever A |
| drop: csv/tsv export (paste tab picked) | 17 | 10 | 4.1 | lever 3 |
| drop: near-copy | 8 | 6 | 3.1 | lever B (t15458cv c1/c3 and t994v2/c1 are also G) |
| unrelated (over-pick) | 22 | 17 | 5.1 | lever C |
| miss-key | 5 | 3 | 1.2 | filter/WHERE |
| error (timeout 150 s / exit=1) | 16 | 8 | 1.6 | lever 6 |

Tiers by recent fails:
- **Recent-solid (0/8), 33 rows.** Already fixed by K1/K3 and earlier work; 8 of them are error-only.
- **Recent-flaky, 51 rows.** About 15 lost/run. This is the coin-flip zone.
- **Recent-mostfail (≥6/8), 12 rows.** Treat these as hard: t17660v2/c1, t20328v1/c1, t3511v2/c2, t11375v3/c1, t1520v1/c3, t15458cv/c3, t8592v2/c2, t1000cv/c1, t1265v2/c1, t15428v1/c2, t2690v1/c2, t5986v2/c3.

Worst recent flaky by family:
- **partner:** t4676v2/c1 (5), t994v2/c1 (5), t22877v2/c1 (4), t22895v2/c2 (4), t323v2/c1 (4)
- **csv:** t18561cv/c3 (5), t21829v2/c1 (4), t2931v2/c2 (4), t5255v2/c3 (4)
- **unrelated:** t3358v2/c2 (5), t20336cv/c2 (3)
- **miss-key:** t5207cv/c1 (5), t22154v1/c3 (4)
- **error:** t3501cv/c3 (4)

Box effect:
- Per-box pass rate over all gold runs: cj01 .746, U41JR .761, X9H3A .768, c08 .781, cj08 .831, WI1L1 .848.
- Within one iteration, X9H3A is lowest every time (62/64/63 of 82) and WI1L1 highest (75/71/71 of 83).
- This is confounded by the shard case mix and by older code in the cj01/U41JR runs.
- All runs use gpt-5.6-sol. Pin the gate boxes and the shard map so A/B runs see the same mix.

ERROR by box: U41JR 12, WI1L1 7, cj01 6, X9H3A 6, c08 2. That is 31 × "cancelled: prg-ask timeout 150" and 4 × exit=1. The high-call rows are t9514v2/c3 (7.9 calls), t15872v1/c2 (7.4), t10708v1 (6.7) and t21280v2/c2 (6.7); these are the ones that time out.

## Proposed K5 order
1. Ask ORCH/user to OK the G edit to gold250. Re-grade existing runs with no model calls; expect about +8.
2. Lever 6: timeout 150 → 240 s plus 1 retry. Lever 7: from now on, gate on the mean of r1 and r2.
3. Lever 3: raw-export rule, gated by plan-replay first.
4. Lever A as a builder partner-add, gated on the 35 A rows.
5. Levers C and B.

## Evidence
- Best run 208/250. [`gold.k_sibling.r1` / `gold.master.r1` ledgers; plan 75 K0, `ce8522c`]
- K1 copycut and K3 sibling landed; K2 family hint EXHAUSTED. [`0d0727c`] [`47f6090`] [`ce8522c`]
- 18 runs with ≥245 rows; 135 always-PASS, 42 never-PASS, 96 flaky. [`/workspace/askbench-eval/gold.*/shard.*/ledger.jsonl`, /tmp/flaky3.py → /tmp/flaky.json]
- 101 flips over 61 rows across 5 same-code run pairs. [/tmp/flaky2.py over gold.*.r1 vs .r2 ledgers]
- Expected PASS on recent code is 205.8. [/tmp/flaky.json fails_recent over 8 recent iterations]
- 31 × "cancelled: prg-ask timeout 150" and 4 × "prg-ask exit=1" in why_grade of ERROR rows. [ledger `.why_grade`, verdict=ERROR]
- 9 grader-suspect rows: a join.files entry is absent from answer_sql FROM/JOIN. [`askbench-eval/sets/gold250.jsonl` `.join.files` vs `.answer_sql`, /tmp/rc42.json]
- Per-box pass rate .746–.848. [ledger `.box` × `.verdict`, 18 iterations]
