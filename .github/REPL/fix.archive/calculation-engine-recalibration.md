# Calculation engine recalibration (CER): a model-free grader from the agentic rubric, the final xlsx files, and EVN PASS/FAIL history

Origin: cluster plan 126 Phase V (2026-10-25). Tool: `EAEval_Codebase/src/hc3b_cer.py`; audit: `src/hc3b_gold_verify.py`.
WI name (user 2026-10-25): "calculation engine recalibration".

## Problem
The EVN graders are agentic: an LLM reads a prose rubric. Our compiled rules (B.1 of 126, `rule03` of EAEval 03)
can only keep the checks whose rubric text contains an expected value. For hc3b most checks had no expected value,
so only format checks and "any formula" checks were left. Those passed EVN FAIL finals with 1.0 and gave
42/44 NORULE. The expected values are not in the rubric text. They are in the workbooks that EVN already
graded PASS.

## Method (0 model calls, 0 bench runs)
1. **History, not one week.** Take all EVN builds (`data/rows.parquet`, 1186 builds). For each case keep at most 10 PASS
   finals (distinct models first, then newest) and at most 10 FAIL finals, each with its `initial_state.xlsx` and its
   stored EVN verdict (`fetch`). A case with 0 PASS finals is dropped from the benchmark (6 hc3b cases).
2. **Split before you look.** BUILD = 2/3 of the PASS finals. HOLD = the other PASS finals plus all FAIL finals.
   Mining reads BUILD only. The pure function `make_rules(case, man, feats)` is the mining step; T1 of the audit
   proves that changing the HOLD features does not change the rules.
3. **Recalibrate through ONE calculation engine.** Every final is recalculated by desktop Excel on the box's Windows host
   through COM. powershell.exe runs from WSL with Excel hidden, read-only, macros off. It runs
   `CalculateFullRebuild`, then `SaveAs final.xlsx.xl.xlsx`. One Excel process serves the whole batch and kills
   only its own PID. Files that fail in the batch are retried alone. Cell values are read from the Excel recalc,
   not from the saved cache. A formula whose saved cache differs from the Excel recalc is **stale**: that is a
   recompute miss, logged per final. Excel is the only engine:
   - LibreOffice returned **0 without any error** on 120 of the 218 formula cells of finbench_216 (cross-sheet SUMIF).
     Excel matched the saved cache on 218 of 218. User ruling: "if diagree, Excel is right" -> "remove LibreOffice at all".
   - If the host has no Excel, the tool stops. There is no fallback engine. wserver is not used (it has no headless mode).
4. **Mine numbers near labels (`num_near_label`).** Candidates are numeric cells that are new or changed compared with
   `initial_state` (input copies are skipped unless the rubric names the number). Group them by value: within 1%
   relative, or within 0.5 for integers; sign is ignored; scales x100, x0.01, x1000 and x0.001 count as the same value.
   Keep a group if it is supported by at least max(2, ceil(0.6 * nBUILD)) finals from at least 2 models. With 3 or
   fewer BUILD finals, the value must also appear in the agentic rubric text (`report/hc3b.rubric/<case>.json`).
   The rule's labels are the row/column label tokens shared by at least half of the supporting finals. Matching
   uses value + label, never the cell address. Keep at most 12 rules, preferring rubric-corroborated values, then
   the widest support.
5. **Rigor rules.** Three model-free checks:
   - recompute: Excel recalc equals the saved cache on at least 98% of formula cells;
   - output present;
   - no `#REF!`, `#VALUE!` or `#DIV/0!`.
   A rigor rule is kept only if at least 80% of the BUILD PASS finals meet it. Weights: numbers 0.75, rigor 0.25;
   pass at 0.8.
6. **Gate against EVN.** Grade the HOLD finals and compare with the stored EVN verdict. A case passes the gate when
   agreement is at least 85% and at least 1 HOLD PASS passes. Otherwise the rules get one fix round. If the case
   still misses, it goes to `report/hc3b.gold.v2/listed.tsv` with the disagreeing build ids, for the user. Cases are
   never silently dropped. Benchmark gate: the sub-eval pass rate is within 0.05 of EVN.
7. **One grader for both sides.** `hc3b_rules.grade_v2` grades EVN finals and our finals with the same function
   (Excel recalc, then the rules).

## How to trust it (audit `hc3b_gold_verify.py`, T1-T7)
- T1: leakage. HOLD features set to junk -> the rules do not change.
- T2: determinism. Running twice gives the committed rules.json.
- T3: negative controls. Each must FAIL:
  - initial-as-final;
  - every rule value x1.10;
  - empty output;
  - +1 error cell.
- T4: in-sample. BUILD finals pass.
- T5: shuffled labels. Real agreement minus shuffled agreement must be at least 0.15.
- T6: five re-splits give stable agreement.
- T7: bias. Per-model pass rate and pooled pass rate vs EVN; stale cells in PASS vs FAIL finals.

## Known limits
- If the answer lives in the chat and not in the workbook (analyze-data_42), the case gets rigor-only rules.
- Prose-only answers (finbench_213) get rigor-only rules too.
- If FAIL finals carry the same numbers as PASS finals, the numbers cannot separate them (cc55, f213). EVN failed
  those finals for a reason that is not a number.
- With 1-3 PASS finals the case is low_evidence and needs rubric corroboration.

## Use elsewhere
This method complements rule03 (EAEval 03 R03-RULE), which compiles rubric checks that carry an expected value.
When the expected value is only in PASS workbooks, use CER. It needs EVN PASS finals for the case, plus Excel on
the Windows host.
