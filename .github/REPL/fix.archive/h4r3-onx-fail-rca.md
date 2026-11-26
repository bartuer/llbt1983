# h4r3 onx — RCA of the 10 non-pass cases (D5r, aborted 16:06Z)

Run: prg d797438, oa dd264baab40, image merge-e1946d1, lserver. User stopped the run
("skip current run, focus on all fix, then rerun"). 16 onx cases finished:
6 PASS, 5 FAIL, 5 ERROR (off: 1 PASS). The run was killed before it wrote report.json, so each
FAIL was regraded from its final xlsx (`cihc-bench.py --grade`) on its box
(tools: /tmp/h4r3/{sum,tl}.py, regrade.sh).

## Per case

| case | box | verdict | grader / error | root cause | bucket |
|---|---|---|---|---|---|
| S1/CIH-07 | c05 | FAIL | Inbound_Containers!A1:J4 mismatch | Plan rejected and missing tables. Then the agent made a symlink subfolder, `bin2md --corpus failed` rc5 ×4, and fell back to a hand-written Excel write. | D (+A) |
| S1/CIH-04 | c04 | FAIL | missing rows C001..C006 | Wide plan; writer left Review_Output with 1 blank data row. The agent checked and stopped. | A |
| S3/19573-fl-hotel | c05 | FAIL 0.667 | Missing column 'Metric' | Writer dumped raw `agg:n, agg:sum_*, agg:max_*` instead of the Metric/Value layout; the needed avg was missing. | A |
| S3/7380-fac1050 | c05 | FAIL 0.0 | missing rows row_count, act_cases_total, ... | Wide plan ~29.6 MB; agg over every column (sum facility_id); the named metric rows were never produced. | A |
| S2/4031-1538 | c06 | FAIL rc=1.0 | Missing column 'Document' | **All values right.** Writer put raw columns (manufacture_date, ...) with no Document column, and the last ask overwrote Sheet1. | A |
| S2/2061 | c05 | ERROR | execute 37 did not settle in 60 s | Over-budget wide ask ("no cut fits"); commits-v3 = 9 data scripts plus a 1×173 garbage header; Excel stalled. | B |
| S2/9072 | c06 | ERROR | execute 40 did not settle in 60 s | Wide ~2.96 MB, 11 data scripts; Comparison got a 1×62 header only; re-ask per metric, and the Excel write stalled. | B |
| S1/2112.01 | c17 | ERROR | TIMEOUT 605 s | First prg-ask ran more than 120 s; the agent polled it and never wrote Sev3_Findings. | C |
| S3/7371-wtg12 | c04 | ERROR | TIMEOUT 605 s | Wide ~86 MB "no cut fits"; Answer = `agg:n 2428`; the PRG_ASK_PLAN re-ask (4464 rows) hung, the agent killed it, and the 3rd ask ran past 605 s. | C (+A) |
| S4/p54-finbench-170 | c04 | ERROR | grader rc=1 `load(d, work)` (al-grader eval-vnext) | Harness: no grader case matches. The agent also bypassed ctxcore (pure Excel). Not a prg defect. | E |

(4031-1702 was in flight at the kill and is not counted. Its final xlsx regrades FAIL with value_recall 1.0 and a regex row rule, which is also bucket A.)

## Buckets → fix owner

| bucket | n | cause | covered by |
|---|---|---|---|
| A layout | 5 (+2 secondary) | The writer emits raw t.* / `agg:*` headers, not the asked layout (Metric/Value, Document, named rows). The "wide first, cols/agg not applied" plan has no projection to the question's columns. | **Uncovered.** Needs a new WI: 81 precise SQL (projection to asked headers) plus 54 writer layout. |
| B 60 s settle | 2 | Unbounded wide plan → many data scripts / large commits → Excel execute > 60 s. | U7 (batch twins, smaller commits) plus a wide-budget cap. The cap is not covered: new WI. |
| C 605 s timeout | 2 | prg-ask too slow on huge corpora (wide 86 MB); the agent waits, then re-asks. | 81 K.4/K.5 (concurrent token stream gives an early answer) plus the wide cap (B). |
| D symlink corpus | 1 | prg-silo `find -type f` skips symlinks → rc5 kills the ask. | 81 K.1–K.3 (94187e). |
| E harness | 1 | finbench grader load error. | Bench owner: fix the grader case map. |

Cross-cutting waste, seen in most traces:
- `ctxcore-officejs: answer needs N scripts; rerun with --out-dir` exits 1 on the first call.
- Hand-written PRG_ASK_PLAN files fail the schema (`not an ask_plan`).
- `no_twin: batch: one name per op` is the U7 gap.

These are skill/UX fixes; fold them into the bucket-A WI.

Key takeaway: in 2 of 5 FAILs value recall is 1.0. The data is found, but it is not shaped
to the question. Bucket A is the top lever, ahead of the symlink fix.

## Fix: 81 Phase L, bucket A (2026-10-08, c05, room commits 20261008T164855Z-f7ae5d)

- The question's output spec is now an input to prg-ask:
  - `ask-shape.js --extract` puts it in `INTENT.slots.shape`.
  - `--build` writes `answer.shape {sheet, at, layout, headers, rows, src}`.
  - Asked layouts: Metric|Value, one row per document, named row ids.
  - An asked header or row with no value sets `meta.shape_miss` and prints one stderr line.
- Frozen-plan regrade inputs, from `test/ask-shape.test.sh` (36/36):
  - 4031-1538: Document + Water % w/w gives 5/5 PDFs, all values matching gold.
  - 4031-1702: 4/4 rows.
  - 19573: 251 / 12559 / F4175378.
  - 7371: 2428 / 2024-08-03 07:20:00.
  - 7380: 1830 / 1873991 / -14987 / 04736.
  - No `agg:` header anywhere.
  - CIH-04: extractor plus a synthetic build only, because the corpus is not on this box.
- Cross-cutting fixes:
  - L.5: ctxcore-officejs with N>1 chunks now uses a tmp out-dir (OA 4f24c38b7d2).
  - L.6: a bad PRG_ASK_PLAN gets rc 2, the required fields, and an example.
- Regression check, replay of gold250+hold250: 443/500 with shape on and 443/500 at base, 0 flips.
- Still open:
  - L.3w: the 54 writer writing `answer.shape` verbatim (room dev).
  - L.4r: the in-prg re-plan rung.
  - L.9: rerun of the h4r3 failed cases.

## K.8 / L.9 — rerun of the 11 non-pass cases, tag `h4r3fix` (2026-10-08 19:55–20:40Z)

Run: c05 (odsp), cluster 2756dfa (contains a0a0d9b K.2–K.7), OA e1e513befc (L.3w),
hot-synced into officeagent-on/-dev (`ctxcore-hotsync.sh --check` all ok), lane on, arm onx,
`server.py bench --pair --arm wserver --tag h4r3fix --arms onx --only <11>`.
Ledger: `askbench-eval/h4.h4r3fix.onx.r1/shard.CPC-bazho-42YC9/ledger.jsonl`; debug dirs in
`h4.debug/h4r3fix.onx.r1/`. Each FAIL was regraded with `cihc-bench.py --grade`.
(c01 was tried first. Its Excel pane never called back: `did not connect within 120000 ms`, the gate-5
symptom in walt-four-gates. Its single ERROR row is in `shard.c01` and is **excluded**.)

| case | h4r3 | h4r3fix | Δ | grader / error (h4r3fix) | asks (precise/bytes, OB=over_budget) | corpus failed | rg/jq | shape_miss |
|---|---|---|---|---|---|---|---|---|
| S1/CIH-04 | FAIL | FAIL | = | missing rows C001..C006 (2/3) | 2× wide 9 KB | 0 | rg+jq run 2/2 asks | – |
| S1/CIH-07 | FAIL | FAIL | = | Inbound_Containers!A1:J4 mismatch (2/3) | 2× wide 6 KB | **0** (was rc5 ×4) | 2/2 | – |
| S1/2112.01 | ERROR TIMEOUT 605 s | FAIL (159 s) | ↑ err→fail | Missing column 'Key' | 4× wide 416–638 KB OB | 0 | 4/4 | – |
| S2/9072 | ERROR settle | ERROR settle | = | execute 21 did not settle in 60 s | wide 2574 KB OB, 617 KB OB | 0 | 2/2 | – |
| S2/2061 | ERROR settle | ERROR settle | = | execute 32 did not settle in 60 s | wide 1321 KB OB | 0 | 2/2 | **hit**: `row Kestrel_RevA_sch_draft3.pdf: Min` |
| S2/4031-1538 | FAIL (Missing 'Document', values right) | FAIL recall 0.0 | ↓ | Worksheet Comparison does not exist (wrote Sheet1 only) | 2× wide 35 KB, 401/272 KB OB, 1 no-plan 401 KB OB | 0 | 5/5 | – |
| S2/4031-1702 | FAIL recall 1.0 (regraded) | FAIL recall 1.0 | = | row rule: Reference transactions=104660 vs `^12,?880` | wide 139 KB OB, 50 KB | 0 | 2/2 | – |
| S3/19573-fl-hotel | FAIL 0.667 | **PASS 1.0** | **↑** | – | (pass: debug dir not kept) | – | – | – |
| S3/7371-wtg12 | ERROR TIMEOUT 605 s | FAIL 0.5 (536 s) | ↑ err→fail | Missing column 'Metric' | wide 72/71 KB OB, 54 KB | 0 | 3/3 | **hit**: `row outage_start_ts_local: Value` |
| S3/7380-fac1050 | FAIL 0.0 | FAIL 0.25 | ↑ recall | missing rows row_count, act_cases_total, delta_total, max_act_cases_store | 5× wide 2–130 KB (3 OB) | 0 | 5/5 | – |
| S4/finbench-170 | ERROR grader load | ERROR grader load | = | `cihc-bench.py --grade` rc=1 `load(d, work)` | 0 asks (agent bypassed ctxcore) | – | – | – |

**Totals:** h4r3 was 0 PASS / 6 FAIL / 5 ERROR. h4r3fix is **1 PASS / 7 FAIL / 3 ERROR**.
Two C-bucket timeouts became FAILs that finish in time (2112.01 at 159 s, 7371 at 536 s). 19573 now passes.
Recall improved on 7380 (0→0.25) and fell on 4031-1538.

Readout per fix:
- **K.1–K.3 (corpus / symlink, bucket D):** fixed. There are 0 `corpus failed` lines in all 10 traced cases, including CIH-07, which had rc5 ×4 at h4r3. CIH-07 still FAILs on layout (bucket A).
- **K.6 (prg-raw rg/jq):** working. Every ask dir (27/27) wrote `raw.rg` and `raw.jq` (plus `raw.parallel`).
  The agent's own stream has no direct rg/jq calls; the agent does not call them itself.
- **K.4/K.5 (bucket C):** the two 605 s TIMEOUTs are gone.
- **L.3 shape:** `meta.shape_miss` fired on 2 cases (2061 and 7371). Both name the exact missing header
  or row the grader then rejected ('Metric' on 7371).
  - The shape is detected, but the writer still emits the wrong layout. L.3w (`answer.shape` verbatim)
    did not land in the written sheet on these cases.
- **Still open:**
  - Bucket A: layout/projection, 6 of the 7 FAILs. Every ask ran `precise=wide`, so precise SQL never selected a narrow projection.
  - Bucket B: 60 s settle on 2061 and 9072. Both are over-budget wide asks of 1.3–2.6 MB, and there is no wide-budget cap yet.
  - Bucket E: the finbench grader is unchanged.
