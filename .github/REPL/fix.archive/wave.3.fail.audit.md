# wave 3 failed-bench audit (115.T mrr_variance + G1-G4 levers) -- w3g6 orch 2026-10-24T18:00Z, 0 model calls

Pins after the sync (cluster ac581743): ssg 1519e38, bin2md 944e28f, OA 8e4e008.
Fleet `bench-ready -b all` 18:00Z: READY 18/31.
- c01/c02/c04/c05/c06/c11*/cj11: excel-cihc-grader AHEAD 2787a2f != pin 5e6e0b2. Not mine: grader repo, pin row L90.
- c03: root fs RO, every repo stale. NEEDS_HUMAN.
- c04: bin2md AHEAD 59ab8ea. This is 15 F's commit and it is not pushed.
- c07/c15: lserver AHEAD aca2890.
- c09: devloop off.
- c11: unreachable.
- cj09: wwwrootsdx AHEAD.
- helix: not a bench box.

The bench boxes c00 and c08 are READY. c10, c12-c17 and cj00-cj10 (except cj09) are also READY.

## 115.T: why onx spec scored 2/4 and no-spec 0/4 on mrr_variance (askbench-eval h30.debug/115.T)

Evidence: legs/*/S5__mrr_variance/prg/files-*/ask/*/ (sql.*.txt, intent, meta).
I rebuilt the corpus locally with `bin2md --corpus` on MRRData.xlsx from c03:/workspace/.h4/115t-spec.

| # | finding | cause (measured) | owner | model-free gate |
|---|---------|------------------|-------|-----------------|
| F1 | wrong measure in 9/9 onx legs: `SUM(t."account_type")` / `SUM(t."mrr")`. The plan never sums the asked month columns | intent `task`=["count"], shape={sheet}. "MRR Dec 2024 / Dec 2025 by account type" never reaches a month column. meta.precise=fallback | 115 U.1 (prg ask plan) | fixture replay: the agg SQL for mrr_variance names `dec_2024` and `_1767139200` and GROUP BY account_type |
| F2 | the Dec-2025 column cannot be found by its label | header cell CY13 is `{v:1767139200,t:date,vf:"2025-12-31T00:00:00Z"}`. bin2md src/schema.c:1133 writes `.v` (epoch) into hdr[] and the schema name is "1767139200". 107 date headers carry epoch names. The one text header "Dec-2024" becomes `dec_2024` | bin2md 12 (115 U.2) | `jq '.tables[].columns[]\|select(.sqlname=="_1767139200").name' schema.prg.json` == "2025-12-31" |
| F3 | b1/b2 split, wrong key edge | the sheet splits into b1 (hdr 3, filters + Customer/Account Type) and b2 (hdr 4, months), joined by rowid. clean.spec k-edge customers.customer__key <-> b1.acv_range__key is mislabeled | 115 U.3 | spec validate rejects a k-edge whose sampled overlap is 0 |
| F4 | text-number cells | CM122 '35,472,400', CY162 '49,891,900', CY2088 '3,131,900'. bin2md already emits `dec_2024__num` / `_1767139200__num` (sum 1,490,983,100 / 3,135,547,100), but the plan sums the raw columns | 115 U.1 | same replay: the SQL uses `__num` where it exists |
| F5 | apply incomplete -> raw-source rebuild; readback reports ok:true | 115.T legs. Readback checks that the target exists, not row completeness | 115 U.4 (OA ctxcore readback) | ctxcore test: partial apply -> readback ok:false |
| F6 | wide100k turn 1: 829850.99 stored as TEXT -> strict FAIL | writer keeps the digits as a string | 115 U.4 | ctxcore test: numeric string -> number cell |

Not a cause: the SAMPLE marker reached the model in 8/8 traces (Phase S works).

## G1-G4: state and next lever

| group | measured | blocker | lever | owner (route) |
|-------|----------|---------|-------|---------------|
| G1 hc3b (44) | onx >= offp | residual losses are the cc62 grader and the f125 apply-pass gate | 123 done; next is the 118/123 follow-up | other orch, nudge only |
| G2 af03 (42) | working | needs a re-measure on the new pins with H+P | 124 Z with >= 4 rounds | 124 orch |
| G3 wide (19) | onx > offp on the pool; mrr_variance is the loss | F1-F6 | **115 Phase U (mine)** | w3g6 |
| G4 aug-7 (1) | really hard | 117 G [0/3], Y TODO | 117 G/Y on the new pins | 117 orch |
