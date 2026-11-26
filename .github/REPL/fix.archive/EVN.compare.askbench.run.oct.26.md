# EVN vs our askbench runs on the h105 cases (window 2026-10-07 .. 2026-10-22/27)

Measured 2026-10-27 by cj01_w3g1_orch (plan 126 lead orch).
- EVN side: `/workspace/datasets/EAEval_Codebase` read with duckdb (python), using `data/rows.parquet`
  and `subset/h105.jsonl`. EVN data ends 2026-10-22T09:17Z.
- Our side: the `cli eval --ls` ledger, dumped 2026-10-27 (798 rows, 2026-10-03 .. 10-27).

## Summary
- Since 10-07, EVN ran **74 of our 99** h105 cases **4,120** times, from **365 builds**, using 11 models
  and 2 harnesses (ghcp, cowork).
- Over the same cases we ran **~1,638** case-runs, from **56 bench rows / 26 launches**, covering 99 cases.
- When only gpt-6.1-sol is counted, EVN has **647** runs on 68 cases. That means **we run 6.1-sol on these cases
  about 2.5x more than EVN**, and our run covers h19, which EVN never runs.
- On the 68 shared cases, ours **75.0% vs EVN 59.7%**, with case agreement **66%** (17 ours-P/EVN-F vs 6 ours-F/EVN-P; see per-case section).
- Set-level 6.1-sol pass rates look **roughly at parity**: EVN 55.6%, ours 52.9% across all rows and 70-72% on the
  latest h105.99. The set-level split below is mixed.
  Graders differ: EVN uses an agentic per-check judge, ours is the unified excel-cihc grader. So this is a level check,
  not a per-case agreement.

## EVN, all time (context)
| | rows | builds | distinct cases | window |
|---|---|---|---|---|
| all EVN | 65,902 | 1,186 | 1,900 | 08-23 .. 10-22 |
| since 10-07 | 30,505 | 529 | 1,090 | pass 57.1% |
| h105 overlap, all time | 9,156 | 811 | 81 / 99 | pass 43.2% |
| h105 overlap, since 10-07 | 4,120 | 365 | 74 / 99 | pass 47.7% |

## Coverage of h105 since 10-07 (EVN)
| set | our cases | EVN cases | EVN runs | EVN builds | EVN pass |
|---|---|---|---|---|---|
| af03 | 42 | 36 | 2,194 | 244 | 49.9% |
| hc3b | 38 | 38 | 1,926 | 329 | 45.3% |
| h19  | 19 | 0  | 0 | 0 | -- |

- All time, h19 has exactly one EVN case (cd12_consulting-bench_153, 13 runs, all before 10-07). The 18 other h19
  cases come from bench sets EVN does not run (office-retail, itbench, healthcare, finch, supply-chain dataset2, and so on).
- Join caveat: h19 and af03 EVN ids such as `dataset:38` collide across suites. The join therefore also requires the EVN `suite`
  to appear in our case name. A naive id-only join overcounts (84 cases / 9,400 rows all time).

## 6.1-sol only, by set (EVN since 10-07 vs ours since 10-07)
| set | EVN 6.1-sol runs | EVN cases | EVN pass | our case-runs | our pass |
|---|---|---|---|---|---|
| af03 | 347 | 31 | 64.8% | 210 (af03.42) | 76.2% |
| hc3b | 300 | 37 | 44.4% | 220 (hc3b.44) | 36.8% |
| h19  | 0 | 0 | -- | 95 (h20.19) | 86.3% |
| h105.99 | -- | -- | -- | 693 | 70.0% |
| total | 647 | 68 | 55.6% | ~1,638 | 52.9% |

- On af03 we pass more than EVN (+11 pts). On hc3b we pass less (-8 pts); our hc3b.44 also includes 6 cases outside h105.
- Our h105.105 rows (420 case-runs, 13.8%) are early runs scored with the old grader or before data fixes, and they pull our total
  down. Latest c126g (r1/r2) = 72/99 on both.

## Grader split on EVN 6.1-sol (since 10-07)
| set | EVN grader | cases | runs | pass |
|---|---|---|---|---|
| af03 | PROSE (LLM judge) | 30 | 339 | 65.8% |
| af03 | af_grade (rules) | 1 | 8 | 25.0% |
| hc3b | PROSE (LLM judge) | 26 | 272 | 39.5% |
| hc3b | af_grade (rules) | 11 | 28 | 100% |

- Both sets are mostly LLM-judged on EVN, so judge mode alone does not explain the hc3b gap.
  What it does explain: hc3b PROSE cases are hard (39.5%), its 11 rule-graded cases all pass, and af_grade there is only 28 runs.
- Our side is model-free: hc3b uses rules v2, af03 uses rule03, h19 uses cihc_af (plan 126 G2). hc3b_judge is a reference column only.
  Superseded by the per-case section below: on the SAME cases, ours >= EVN on both sets. The set-level -8 on hc3b is a
  case-mix and window effect (our hc3b.44 rows include older grades and 6 non-h105 cases), not a stricter grader.

## Per-case agreement: our c126g (r1+r2) vs EVN 6.1-sol (since 10-07), 68 shared cases
Source, ours: `/workspace/askbench-eval/h105.c126g.onx.r{1,2}/shard.*/ledger.jsonl` (99 cases x 2, grade_sha 6fb0b2ed4e,
OA ec0a9fedba, CD c1a8470637, ctxcore onx). Per-case verdict = majority of the 2 runs (>= .5). EVN verdict = mean pass >= .5 over its runs.

Level on the same cases:
| set | our cases | ours (all) | shared | ours (shared) | EVN (shared) |
|---|---|---|---|---|---|
| af03 | 42 | 71.4% | 31 | 82.3% | 55.7% |
| hc3b | 38 | 67.1% | 37 | 68.9% | 63.0% |
| h19 | 19 | 86.8% | 0 | -- | -- |
| all | 99 | 72.7% | 68 | **75.0%** | **59.7%** |

Confusion (cases):
| set / EVN grader | n | both P | both F | ours P / EVN F | ours F / EVN P | agree |
|---|---|---|---|---|---|---|
| af03 / PROSE | 30 | 17 | 4 | 8 | 1 | 70% |
| af03 / af_grade | 1 | 0 | 0 | 1 | 0 | 0% |
| hc3b / PROSE | 26 | 10 | 6 | 8 | 2 | 62% |
| hc3b / af_grade | 11 | 8 | 0 | 0 | 3 | 73% |
| **all** | **68** | **35** | **10** | **17** | **6** | **66%** |

Reading:
- Disagreement is lopsided. 17 cases have us PASS / EVN FAIL against 6 the other way, so our model-free graders are more lenient
  than EVN's agentic PROSE judge. This is the opposite of the earlier hypothesis.
- 16 of the 17 ours-P/EVN-F cases are EVN **PROSE** (LLM judge) cases. Either the rubric asks for something our rules don't
  check (rules v2 / rule03 recall gap), or EVN's judge is noisy. Several have EVN 0/N over 10+ runs
  (finbench_181 0/16, hc3b_finbench_185 0/12, finbench_174 0/12), which is consistent, so it is not judge noise. Those are
  real rubric checks we miss.
- 3 of the 6 ours-F/EVN-P cases are EVN af_grade (rules) cases with EVN at 100%. There we are the strict side:
  collection-coverage_62 (8/8 EVN), analyze-data_42, moonshot-basic_92 (1 run each).
  analyze-data_13 (another hc3b_cer case) shows `readback.apply incomplete`, so some of our FAILs may be apply / impl, not grade.
- The level gap (ours 75% vs EVN 60% on shared) comes almost entirely from af03 (+27 pts). af03's rule03 is the most lenient
  relative to EVN PROSE.

Disagreements (set | case | EVN grader | our grader | EVN n | EVN pass | ours pass | cell):
|set|case|EVN grader|our grader|EVN n|EVN p|ours p|cell|
|---|---|---|---|---|---|---|---|
|af03|af03_finbench_94|PROSE|rule03|3|0.0|1.0|ours P / EVN F|
|af03|finbench_1|PROSE|rule03|10|0.11|1.0|ours P / EVN F|
|af03|finbench_107|PROSE|rule03|7|0.43|1.0|ours P / EVN F|
|af03|finbench_112|PROSE|rule03|5|0.0|1.0|ours P / EVN F|
|af03|finbench_155|PROSE|rule03|16|0.44|1.0|ours P / EVN F|
|af03|finbench_176|PROSE|rule03|4|0.0|1.0|ours P / EVN F|
|af03|finbench_184|PROSE|rule03|16|0.81|0.0|ours F / EVN P|
|af03|finbench_59|PROSE|rule03|15|0.14|1.0|ours P / EVN F|
|af03|finbench_78|PROSE|rule03|13|0.25|1.0|ours P / EVN F|
|af03|moonshot-basic_129|af_grade|rule03|8|0.25|1.0|ours P / EVN F|
|hc3b|analyze-data_42|af_grade|hc3b_cer|1|1.0|0.0|ours F / EVN P|
|hc3b|collection-coverage_55|PROSE|None|2|1.0|0.0|ours F / EVN P|
|hc3b|collection-coverage_62|af_grade|hc3b_cer|8|1.0|0.0|ours F / EVN P|
|hc3b|finbench_125|PROSE|hc3b_cer|16|0.75|0.0|ours F / EVN P|
|hc3b|finbench_174|PROSE|hc3b_cer|12|0.0|1.0|ours P / EVN F|
|hc3b|finbench_181|PROSE|hc3b_cer|16|0.0|1.0|ours P / EVN F|
|hc3b|finbench_208|PROSE|hc3b_cer|17|0.06|1.0|ours P / EVN F|
|hc3b|finbench_32|PROSE|hc3b_cer|7|0.0|1.0|ours P / EVN F|
|hc3b|finbench_56|PROSE|hc3b_cer|9|0.0|0.5|ours P / EVN F|
|hc3b|finbench_57|PROSE|hc3b_cer|10|0.0|1.0|ours P / EVN F|
|hc3b|hc3b_finbench_185|PROSE|hc3b_cer|12|0.0|1.0|ours P / EVN F|
|hc3b|moonshot-basic_103|PROSE|hc3b_cer|3|0.33|1.0|ours P / EVN F|
|hc3b|moonshot-basic_92|af_grade|hc3b_cer|1|1.0|0.0|ours F / EVN P|
Effort (6.1-sol): EVN median tool_calls 11 per run on these cases (mean 10.8). Ours: median 9 calls, wall 112 s per case.
Our `tok` is null in the c126g ledgers, so token counts are not comparable here.

## Asks for G7 (audit)
1. Audit the 16 PROSE ours-P/EVN-F cases. For each, pull the EVN `prose_evaluation` rubric check that failed
   (`events_path` in rows.parquet) and decide: missing rule in hc3b rules v2 / rule03, or EVN judge error.
   If it is a missing rule, add it as a model-free check (no per-case code, plan 126 L4).
2. Audit the 3 af_grade ours-F/EVN-P (collection-coverage_62, analyze-data_42, moonshot-basic_92). We are stricter than EVN's own
   rules grader. Check hc3b_cer vs af_grade on the same final.xlsx.
3. Separate apply-incomplete (readback) FAILs from grade FAILs before calling any of them grader issues.

## EVN models on h105 cases since 10-07 (top)
| model | runs | builds | pass |
|---|---|---|---|
| gpt-56-reasoning | 877 | 118 | 41.3% |
| substrate gpt-6-sol | 729 | 49 | 47.8% |
| substrate gpt-61-sol | 647 | 60 | 55.6% |
| substrate claude-opus-5-5 | 604 | 53 | 55.8% |
| substrate gpt-6-astra | 502 | 24 | 40.6% |
| substrate gpt-56-reasoning | 365 | 30 | 44.1% |

## Our ledger since 10-07 (all sets, context)
- 539 rows, 348 launches, ~34.8k graded case-runs, counted from the PASS n/m column (rows with no result count 0).
- Arms: onx 397, offp 48, off 29, on 7, prg (agent/lserver/keyword) 48, other 10.
- Top sets: h4.28 103 rows, h4.only* ~95, cihc.24 27, gold250 21.

## Units (do not mix)
- One of our bench rows = one arm over a whole set (h105.99 = 99 case-runs).
- One EVN build = a slice of benches. It averages ~11 of our cases per build (4,120 / 365).

## Next
- G7 audit asks above.  Re-run this compare after the next h105 tag (same query + ledger glob).

## Repro
```python
import duckdb; c=duckdb.connect()
c.sql("create view r as select * from 'data/rows.parquet' where build_finish>='2026-10-07'")
c.sql("create view h as select sub_eval,\"case\",in_h105,unnest(evn_ids) evn_id from read_json_auto('subset/h105.jsonl')")
c.sql("""select sub_eval, model like '%61-sol%' sol61, count(distinct h."case"), count(*), count(distinct build_id), avg(pass::int)
 from h join r on r.case_id=h.evn_id where in_h105 and (sub_eval='hc3b' or contains(h."case", r.suite))
 group by all""").show()
```
