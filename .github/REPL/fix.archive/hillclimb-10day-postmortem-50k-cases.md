# Postmortem: 10 days of hill climbing, 46k cases and 191k LLM calls (2026-10-05 .. 10-14)

Scope: the plan 75 → 98 hill climb on the **prg ask stage** (plans 75, 81, 84, 87, 88, 90, 93, 97)
and the **harness / ctxcore write stage** (plans 85, 86, 94, 95, 96, 97 H, 98).
Method: [`../postmortem.md`](../postmortem.md) §8. Each claim below is either measured or cites an artifact.
Case taxonomy: [`/workspace/askbench-eval/h4.case/README.md`](../../../../askbench-eval/h4.case/README.md)
(plan 98, [`98.h4.28.case.review.md`](98.h4.28.case.review.md)).

## 0. The one-paragraph version

In ten days we paid for **46,215 graded cases and 190,778 LLM calls** across four benchmarks.
The climb worked:
- e1224 full went from 62.2 % to **97.0 %**.
- gold250 went from 76 % to **98.8 %**.
- hold250 went from 76 % to **92 %**.
- h4.28 went from 5/28 to **27/28**.

The spending was badly shaped, though. **More than half the cases (24.8k, 54 %) were e1224 full
runs.** That benchmark had already reached 90.6 % on day 2. After that, each full run cost
about 13k calls and moved the number by a few points, which a 250-question set could also
detect. A further **~6k cases were A/B runs gated inside the ±14-row single-run noise
band**, and **1,000 cases were graded by a broken grader**. On h4, every remaining failure sits in
one of two places, and neither is the ask stage:
- **The workbook write and recalculation step:** 4 p54 finance/model cases cause 35 % of all h4
  non-PASS rows.
- **The harness transport:** pane_connect, pane_hung, RuntimeError and TIMEOUT cause 36 %.

**The dominant lesson: the bench measured the model, not the bench's own spend.** No gate ever
asked whether a run *could* change a decision before it was launched.

## 1. The payment (measured)

Source: `askbench-eval/**/shard.*/ledger.jsonl` and `h4.case/*/<iter>/row.json`. Each case counts on the
day its run started. Rows are deduplicated on iter+case+q+run, and `replay/` is excluded (0-call re-grades).

| day       |              h4.28 |             gold250 |            hold250 |               e1224 |      cases |   LLM calls |
|-----------|-------------------:|--------------------:|-------------------:|--------------------:|-----------:|------------:|
| 10-05     |                  – |      5,750 / 24,868 |                  – |      6,202 / 27,252 |     11,952 |      52,120 |
| 10-06     |                  – |      5,750 / 25,016 |     3,404 / 15,009 |      3,101 / 13,622 |     12,255 |      53,647 |
| 10-07     |                  – |                   – |                  – |                   – |          0 |           0 |
| 10-08     |        227 / 1,620 |         598 / 2,646 |        250 / 1,104 |      3,101 / 13,587 |      4,176 |      18,957 |
| 10-09     |        238 / 1,359 |                   – |                  – |                   – |        238 |       1,359 |
| 10-10     |        781 / 5,272 |       1,250 / 5,375 |      1,500 / 6,538 |      5,216 / 21,997 |      8,747 |      39,182 |
| 10-11     |          105 / 737 |                   – |                  – |       4,087 / 4,108 |      4,192 |       4,845 |
| 10-12     |        343 / 2,014 |         701 / 2,935 |                  – |      3,101 / 12,887 |      4,145 |      17,836 |
| 10-13     |        454 / 2,622 |                   – |                  – |                   – |        454 |       2,622 |
| 10-14     |           56 / 210 |                   – |                  – |                   – |         56 |         210 |
| **total** | **2,204 / 13,834** | **14,049 / 60,840** | **5,154 / 22,651** | **24,808 / 93,453** | **46,215** | **190,778** |

Cell = cases / LLM calls. Calls per case: e1224 ≈ 4.3, gold/hold ≈ 4.4, h4 ≈ 6.3. The h4 rate is
low because each h4 call is an agent turn, and turns cost far more wall time than prg-ask calls.

## 2. What the money bought

| bench           | start (10-05)        | best                        | runs | note                                                                                                                        |
|-----------------|----------------------|-----------------------------|-----:|-----------------------------------------------------------------------------------------------------------------------------|
| e1224 full 3101 | iter4 1930 (62.2 %)  | **iter6 3007 (97.0 %)**     |    8 | iter5 had already reached 90.6 % on day 2                                                                                   |
| gold250         | master.r0 190 (76 %) | **gold.93.r1 247 (98.8 %)** |   53 | G12 gold90 met 10-06 ([`75.hillclimb.2day.ledger.md`](75.hillclimb.2day.ledger.md))                                         |
| hold250         | base.r1 190 (76 %)   | **s90.r5 230 (92 %)**       |   20 | hold stayed 6–17 points behind gold, so part of the gain is overfit                                                         |
| h4.28           | h4.off.r1 5/28       | **97ga 27/28, 96k6a 27/28** |   62 | 97ga: median 126 s, 4.6 calls/case ([`h4.28.gpt6-sol-vs-luna.speed-accuracy.md`](h4.28.gpt6-sol-vs-luna.speed-accuracy.md)) |

The ask stage itself is close to its ceiling:
- 97 B planbench: no planner model beats the base on both latency and picks.
- The G.1 replay holds 27/28 on the bench.

The latency targets were **missed** ([`97.query-ctxcore-1of10.md`](97.query-ctxcore-1of10.md)):

| metric                       | measured |  target |
|------------------------------|---------:|--------:|
| query mean                   |   15.5 s | ≤ 3.3 s |
| query max                    |   68.7 s |  ≤ 30 s |
| picks equal to base (replay) |   67.5 % |  ≥ 95 % |

## 3. Where the money leaked (measured buckets)

| #  | leak                                                                         |           cases |  calls | share of calls | why it was a leak                                                                                                                                                    |
|----|------------------------------------------------------------------------------|----------------:|-------:|---------------:|----------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| L1 | e1224 full runs after iter5 already passed 90 % (k84, s90.r1, s90.r2, iter6) | 12,404 (4 runs) | 52,579 |           28 % | Each run moved accuracy by ±2–6 points. A gold+hold pair (500 cases, ~2.2k calls) predicts the same direction: gold.93 at 98.8 % came before iter6 at 97.0 %         |
| L2 | iter4, a regression run to completion                                        |           3,101 | 13,597 |            7 % | It was 6 points below iter3. Nothing aborted the run early, although a 250-row prefix would have shown the drop                                                      |
| L3 | K6.1–K6.3 on/off A/B on gold+hold, single run per arm                        | 5,000 (20 runs) | 21,890 |           11 % | Results ranged 201–213 against a ±14-row noise band ([`gold250.fail42.flaky96.rootcause.md`](gold250.fail42.flaky96.rootcause.md) TL;DR 1). Most verdicts were noise |
| L4 | gold graded by the t78 grader while it scored 125–128                        |  1,000 (4 runs) |  4,362 |            2 % | A grader change is a re-grade, which costs 0 calls ([`replay/`](../../../../askbench-eval/replay), as with iter1g). It was run as new LLM work                       |
| L5 | h4 runs with ≥ 4 ERROR rows (93z6, 93z7, 11l, h4r2, …)                       |   285 (11 runs) |  2,067 |            1 % | Harness transport failure. Every row in these runs is unusable                                                                                                       |
| L6 | model-swap h4 runs (luna, 96j7)                                              |    176 (9 runs) |    911 |          0.5 % | The cheaper decision tool (97 B planbench replay) existed. Its verdict was the same: keep sol                                                                        |

**Total avoidable: ~95k calls, about 50 % of the spend.** L1–L4 alone account for 92k calls. None of these runs
produced a wrong conclusion. They produced the right conclusion **2 to 10 times over**.

## 4. What still fails on h4 (since 10-09, excluding luna, z89 and off arms)

1,910 graded h4 rows: 1,490 PASS, 313 FAIL, 107 ERROR, 105 RETRY. Non-PASS rows, ranked by case:

| case                       | non-PASS / rows | class (h4.case taxonomy)              | root lesson ([`h4.case/<case>/review.md`](../../../../askbench-eval/h4.case))                   |
|----------------------------|----------------:|---------------------------------------|-------------------------------------------------------------------------------------------------|
| S4 p54-consulting-bench-65 |          56/105 | C1 pivot-hierarchy, formula-integrity | source discovery, not the write, is the slow step                                               |
| S4 p54-finbench-170        |           50/91 | C1 pivot-join, formula-integrity      | a correct total failed because the required `IFERROR(VLOOKUP…)` chain was missing               |
| S4 p54-finbench-169        |           46/86 | C1 row-map, classification-integrity  | the agent's final prose claimed completion but the workbook failed. Measure 14,079-row controls |
| S4 p54-supply-chain-123    |           33/96 | C1 cartesian-model, recalculation     | cached formula results stayed 0, so it failed every check                                       |
| S2 chip-datasheet 2061     |           24/76 | cross-doc-lookup, evidence-write-fail | multi-chunk evidence write fails 4/4. A REASK with `tables:[]` exits 2                          |
| S4 site103 CRF timeline    |           19/70 | time-window-join                      | filter each source on its own date before joining                                               |
| S1 expired-COI merge       |           18/75 | untyped-date                          | COI Exp is ingested as text (0/30 typed). ctxcore `--apply` picked the docx as output rows      |
| S1 CIH-04 / CIH-07         |      15/72 each | rule-apply / inaccessible-source      | the "no ask" behaviour was a reader bug: the corpus was keyed on the folder basename (98 F)     |

Cause buckets across all non-PASS h4 rows:

| bucket                                                                           | rows | share | stage             |
|----------------------------------------------------------------------------------|-----:|------:|-------------------|
| p54 C1 write/formula/recalc (4 cases)                                            |  185 |  35 % | **ctxcore write** |
| infra (pane_connect 85, RuntimeError 56, TIMEOUT 23, pane_hung 20, BrokenPipe 7) |  191 |  36 % | **harness**       |
| ask selection: over-select, sibling, untyped scalar                              | ~110 | ~21 % | ask               |
| grader_error                                                                     |   16 |   3 % | grader            |

## 5. Lessons (the transferable form)

1. **A bench run is a purchase; gate the purchase, not just the result.** Before any launch, check
   whether the expected delta is larger than the noise band (gold ±14 rows, h4 ±2 cases). If it is
   not, the run cannot change a decision.
2. **Use the smallest set that can flip the decision.** gold+hold (500) carries the ask stage, and h4.28
   carries the agent+write stage. e1224 full is a **release gate**, run at most once per landed
   stack, not once per idea.
3. **A grader change is a replay, never a re-run.** `replay/` and iter1g prove re-grading costs 0 calls.
4. **ERROR is not a verdict.** 107 of 420 h4 non-PASS rows were ERROR. They burn calls, then get
   re-run, and they pollute the A/B comparison.
5. **"PASS-able by the model" is not "PASS-able by the workbook."** On h4, all four p54 cases
   fail after the agent has found the right numbers. The failures come from formula shape,
   recalculation and control totals.
6. **Same lesson as §2 of the cluster postmortem.** A uniform green across arms (K6.1 on/off 204/205)
   was evidence about the probe, here a single draw, as often as about the code.

## 6. Issue-to-attack rank list (input for the next-wave org plan)

Ranked by expected value: calls saved per day, plus accuracy on the remaining failures, divided by cost.
Each row is written to become one plan Goal with a measurable `done_when`.

| rank | issue | stage | evidence | expected payoff | done_when (measurable) | cost |
|---:|---|---|---|---|---|---|
| **1** | **Bench spend gate**: a launcher refuses a run unless `expected Δ > noise` or the run is tagged `release`. e1224 full is limited to 1 per landed stack, with an early-abort on a 250-row prefix | bench / orch | §3 L1, L2, L3: 88k of 191k calls | **−40–50 % calls** at the same decision quality | over 3 days, calls/day ≤ 40 % of the 10-05..10-12 mean with no lost regression catch | small (`h4-wide.sh`, `gold-bench.sh`, `cli eval` wrapper) |
| **2** | **Paired, repeated gating**: decide A/B on per-row paired flips over ≥ 2 pinned-box runs, not on totals | bench | §3 L3; 101 verdict flips over 61 rows on the same code ([`gold250.fail42…`](gold250.fail42.flaky96.rootcause.md)) | stops false landings and false reverts (K2 EXHAUSTED, G5 reverts) | a gate tool emits a McNemar-style p-value or a sign-test verdict; a mutation test shows it rejects a same-code A/B | small |
| **3** | **ctxcore write → readback gate**: after `--apply`, recalculate and read back formulas, check control totals and row counts, then fail closed | ctxcore / harness | §4: p54 4 cases = 35 % of h4 non-PASS; supply-chain-123 cached 0; finbench-169 claimed but failed | h4 +1.5–2 cases/run; removes the 3–4 p54 swing cases | p54 4 cases ≥ 4/5 each over 2 runs; readback verdict logged in row.json | medium |
| **4** | **Harness transport reliability**: pane_connect, pane_hung and TIMEOUT get an auto-retry before the row is written. An ERROR row is never graded as a case | harness | §4: 191 infra rows = 36 % of h4 non-PASS; 11 runs with ≥ 4 ERROR | h4 ERROR → 0; ~2k calls/10d; clean A/B | 3 consecutive h4 runs with ERROR = 0 on 24+ boxes | medium (plan 94/96 J) |
| **5** | **Grader-change replay mandate**: any grader sha change is re-graded from `replay/` (0 calls) before a live run is allowed | grader | §3 L4: 1,000 cases at 125–128 | ~4k calls per grader change; grader share of the gain measured (open K8.2) | the bench launcher refuses a live run whose grade_sha has no replay record | small |
| **6** | **Typed ingest for dates and identifiers**: parse `m/d/yyyy` into `__dt`, keep leading zeros, so a scalar from a doc can bind to a SQL predicate | ask / ingest | §4 COI 0/30 typed; fac1050 identifier-coercion; README cross-case lesson 3 | +1 h4 case; gold/hold untyped-date rows | COI case solved with one `WHERE coi_exp__dt < :d` ask | medium |
| **7** | **Ask over-select on cross-doc noisy folders**: a row predicate for spec lookups, dropping blank `row_key=file` rows, a single-chunk evidence write, and rejecting REASK `tables:[]` before calling | ask | §4 2061: evidence write fails 4/4, ~200 s wasted per REASK; gold A/C levers (16+7 hard rows) | h4 −24 non-PASS rows; gold +3–5 | 2061 5/5 over 2 runs with ≤ 6 calls | medium |
| **8** | **ctxcore FK target selection**: `--apply` must not pick a docx or non-tabular twin as the output rowset | ctxcore | §4 COI: the FK jaccard-1 docx was used as output twice | removes rebuild turns on row-list cases | row-list cases: the `--apply` output table is a sheet in 100 % of runs | small |
| **9** | **Query latency to target**: plan cache warm-start and a single-call schema (97 D/E), and evaluate mini as a speculative first pass checked by sol | ask | §2: 15.5 s mean vs 3.3 s; replay picks 67.5 % | h4 median −20–40 s/case | the G.1 replay meets 97 targets (mean ≤ 3.3 s, picks ≥ 95 %) | large |
| **10** | **Model trials go through planbench and replay first** (97 B tool), and reach the live h4 only after a replay win | orch | §3 L6: 9 runs, verdict same as replay | ~1k calls per model question | no live model-swap h4 run without a planbench row in `archive/q97/` | trivial |
| **11** | **hold/gold gap as an overfit alarm**: report hold − gold next to every gold verdict | bench | §2: gold 98.8 vs hold 92 | catches gold-only wins before e1224 | every gold gate line also prints hold | trivial |

**Suggested wave shape:**
- **Wave A (cheap, do first, pays for the rest):** ranks 1, 2, 5, 10, 11. These are process gates
  with no model work. They should cut the next 10 days' spend by 40–50 %.
- **Wave B (accuracy where it is still lost):** ranks 3, 4, then 7, 6, 8.
- **Wave C (speed):** rank 9, only after Wave B, so latency work is not measured on a moving accuracy base.

## Evidence

- Per-day cases and calls table: ledger union + h4.case row.json, deduplicated (this session, 2026-10-14 09:28Z).
- e1224 trajectory: iter3 68.1 · iter4 62.2 · iter5 90.6 · k84 88.9 · s90.r1 91.9 · s90.r2 96.6 · iter6 97.0; iter1g2 is a 0-call regrade.
- gold best 247/250 (gold.93.r1), hold best 230/250 (hold.s90.r5); K6.1–K6.3 20 runs at 183–213.
- t78 grader runs: gold.t78.r1 128, t78k61 127, t78k62 127, t78nok63 125.
- h4: 62 runs × 28; 97ga 27/28, median 126.0 s, p90 217.2 s, max 338.9 s.
- h4 non-PASS since 10-09: p54 ×4 = 185 rows; infra 191 rows; per-case reviews under `askbench-eval/h4.case/`.
- 97 G.1: query mean 15.5 s, max 68.7 s, picks 27/40 ([`97.query-ctxcore-1of10.md`](97.query-ctxcore-1of10.md)).
- cluster: 919 commits 10-05..10-14, 199 fix/correct-class subjects (21.7 %), 7 reverts.
