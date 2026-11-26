# w7z3 trigger audit: did 139 bypass and 140 batch fire, and what did they save? (2026-10-30)

Source: the existing w7z3 traces (113 cases x1, 9 boxes); no new bench was run.
Tool: `.github/skills/askbench/ask-trigger.sh` (run on each box) plus a ledger join against w6final r1 (onx) and w5offp61 (offp).

## Per-case class (dominant ask), w7z3 vs w6final vs offp

| class | n | PASS z/w6/offp | med wall z/w6/offp | sum dWall z-w6 | calls z/w6/offp |
|---|---|---|---|---|---|
| FULL+BATCH (tables/cells/sheets reject, full_agg fired) | 39 | 30/30/27 | 89/99/52 | -118 | 388/387/170 |
| NODB (no table in any file, tokens-only) | 19 | 17/17/17 | 52/50/41 | -87 | 165/163/81 |
| ROUTE (118 B.2: not a data ask -> officejs) | 14 | 13/12/12 | 57/54/48 | +79 | 103/99/72 |
| BYPASS (139 SIMPLE) | 13 | 10/10/11 | 49/64/40 | **-186** | **86/119**/61 |
| NOCORPUS (all on c00) | 11 | 11/10/11 | 68/73/47 | -30 | 97/113/54 |
| FULL, no batch | 9 | 8/8/8 | 60/67/44 | -56 | 73/78/41 |
| BIGTABLE(+BATCH) | 4 | 2/4/3 | 141/86/78 | +37 | 34/36/21 |

Phase split per case (mean s): pre-ask 13 | ask 10 | apply 6 | **after apply 25 (1.9 turns)**.
For FULL+BATCH: 13 | 25 | 7 | **36 (2.2 turns)**.

## Findings
1. **Bypass is the only lever that measurably worked: -14 s and -2.5 calls per case, with no accuracy loss (one flip each way).** It fired on only 13/113 cases (11.5%).
2. **Batch fired on 41 asks but saved zero turns.** Calls were 388 vs 387, and the agent ran 0 post-ask SQL calls in both runs. The re-check turns 140 assumed are not there; the time goes to Office.js fix-ups after apply.
3. **Bypass rejects** (one per case):
   - tables=55: 15 cases (analyze-data); tables=83: 6 cases. These are multi-sheet workbooks, but the question is about the one selection table.
   - cells 96–425: 9 cases. The 60-cell cap is tiny.
   - sheets=2: 5 cases.
   - tables 2–29: 12 cases.
   - cells=13280: 2 cases.
4. **NOCORPUS: 11/11 c00 asks.**
   - The c00 aserver system prompt said "No files are attached yet". On the other boxes it listed `Attached files: .../rbcb09/files/<case>/files`.
   - The pointer `/workspace/.ctxcore/corpus.on` is written per case, but c00's `officeagent-on` is the 2026-10-16 container (image 1078e4d). The other boxes were restarted 10-29, except c07 (10-15) and c02 (10-20), which do resolve the pointer.
   - c00 results are therefore not onx-comparable. The asks themselves were cheap: 1 s.
5. ROUTE (14) and NODB (19) asks already take about 1 s, so there is nothing to bypass there. Their cost is model turns.

## Targets (raise the trigger ratio; accuracy first)
- **T1: raise bypass from 13 to ≥40 of 113 cases.**
  - Scope SIMPLE to the selection/active table when tables>1 (21 cases).
  - Raise the cells cap from 60 to 500 (9 cases).
  - Allow sheets=2 when the asked table is on one sheet (5 cases).
  - Projected: 35 × -14 s ≈ **-490 s and about -85 calls** per 113. Gate: those 35 cases x1 only, require PASS ≥ w6final.
- **T2: stop investing in 140 batch.** It saved 0 turns. Keep the flag on, since it is harmless.
- **T3: bring NOCORPUS from 11 to 0.** Re-create c00 `officeagent-on` from the fleet image, then re-run only the 11 c00 cases x1.
- **T4 (biggest remaining gap vs offp): after-apply turns.** Today it is 1.9 turns / 25 s per case, and 2.2 / 36 s on FULL+BATCH. Target ≤1 turn: the answer.json apply must be final (number formats, charts and placement in one apply).
