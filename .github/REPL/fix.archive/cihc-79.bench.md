# cihc-79 bench -- excel-agent pairwise, CtxCore flight OFF vs ON (plan 79 Phase Z)

Box cj05. Image officeagent:merge-3828c54, OA a908993, ssg_agent f2ef3d5, model dev-gpt56-sol (Gpt5Slot1).
Cluster 84d23f2 + prg-ask fix 77f3caf. Cases: S1-S4 from askbench/cihc (24 cases), CIH data copied from c13.
Runner: `.github/skills/askbench/cihc/z-bench.py` (ssg-sim `wserver_leg.run_leg`, single turn, 2 repeats per arm).
OFF = default flight overrides. ON = the same overrides + `ExcelAgent.CtxCore:true`. The flight was restored to OFF afterwards and checked (`ctxcore_flight_on()==False`).
Raw legs: cj05:/workspace/.cihc79/{off,on}-r{1,2}.jsonl (96 legs).

## caveats
- **The prg-ask bug was found and fixed during this run (77f3caf).** The container's jq rejected a bare `a or b` as an object value in `named:`. Because of that, every CtxCore prg-ask call failed with a jq compile error. Any ON-arm number recorded before 77f3caf is not valid.
- ON control: `prg.ok` means at least one prg-ask bash call returned rc=0 with cells. wserver's `ctx_ok` does not count these calls. 47/48 ON legs had `prg.ok>0`. The miss is 16378 r2, which ended after 18s without calling prg. 0/48 OFF legs called prg.
- OFF is not corpus-blind: the agent can still `find /` its way to /workspace/datasets. The OFF S3 passes come from this.
- S3 grading is lenient. A leg passes when the gold *values* appear in sheet `Answer` and the source csv is cited (`s3v`). Under the strict CIH `table_row_rules`, S3 is 0/24 in both arms, because gold keys rows by ids like `row_count` that the prompt never names. Those rules need rewording before S3 can be a hero (see pick).
- The S4 pass rule is approximate: value_recall >= 0.9 over new sheets, and every join file must have recall > 0.
- CIH-07 runs turn 1 only (run_leg is single-turn). Cells marked `n/3` are CIH check counts.
- Time is `wall.agent_turn_s`, capped at 300s by the turn timeout. One OFF leg hung in close_session for about 26 minutes. That time is excluded, and the runner now has a 60s close watchdog.
- n=12 per scenario per arm (6 cases x 2 repeats), so this is noisy. In S1, r1 and r2 disagree on 2 of 6 cases in each arm.

## per scenario (n=12 legs per arm; vr = mean value recall; tok = mean input tokens; s = mean agent turn)
| scen | what | OFF pass | ON pass | OFF vr | ON vr | OFF tok | ON tok | OFF s | ON s | ON prg ok |
|---|---|---|---|---|---|---|---|---|---|---|
| S1 | data in workbook (CIH-04/07 + 4 soc) | 2/12 | 2/12 | - | - | 125k | 171k | 81 | 73 | 11/12 |
| S2 | answer lives in a sibling file | 0/12 | 6/12 | 0.17 | 0.53 | 97k | 179k | 38 | 115 | 12/12 |
| S3 | filtered aggregate over 28k-148k-row csv | 5/12 | 10/12 | - | - | 185k | 197k | 48 | 130 | 12/12 |
| S4 | time-keyed cross-file join | 0/12 | 0/12 | 0.00 | 0.15 | 77k | 232k | 32 | 82 | 12/12 |

Reading:
- S1: no gain. The flight costs about +37% input tokens and changes neither pass rate nor time. This matches the plan's D.2 prior (no prg gain when the data is in the workbook).
- S2 and S3: a clear gain, at the cost of about 2-3x agent time.
- S4: recall moves off zero but nothing passes. The join is still beyond one turn.

## per case (cells: pass, vr | s3v | CIH checks, agent-turn s, input tok)
| scen | case | OFF r1 | OFF r2 | ON r1 | ON r2 |
|---|---|---|---|---|---|
| S1 | CIH-04 | P 3/3 72s 138k | F 2/3 42s 93k | F 2/3 81s 119k | F 2/3 78s 159k |
| S1 | CIH-07 | F 1/3 48s 79k | F 1/3 300s 58k | F 1/3 72s 161k | F 2/3 71s 113k |
| S1 | soc-17-2081.00_task-1366_v1 | F 0/1 68s 184k | F 0/1 102s 155k | F 0/1 75s 176k | F 0/1 90s 368k |
| S1 | soc-17-2112.01_task-16378_v1 | F 0/1 68s 170k | F 0/1 78s 180k | P 1/1 90s 201k | F 0/1 18s 40k |
| S1 | soc-19-1032.00_task-203_v1 | F 0/1 63s 124k | F 0/1 54s 92k | F 0/1 81s 211k | F 0/1 68s 170k |
| S1 | soc-43-6014.00_task-20280_v1 | P 1/1 44s 110k | F 0/1 36s 116k | P 1/1 75s 163k | F 0/1 76s 176k |
| S2 | soc-11-9072.00_task-21415_cv-be521 | F vr0.00 42s 108k | F vr0.00 39s 105k | F vr0.00 72s 131k | F vr0.00 66s 119k |
| S2 | soc-11-9179.01_task-20317_v1 | F vr0.00 38s 107k | F vr0.00 42s 107k | P vr0.67 57s 147k | P vr0.67 60s 147k |
| S2 | soc-13-1023.00_task-1153_cv-cffb80 | F vr0.00 44s 125k | F vr0.00 38s 105k | F vr0.67 87s 203k | F vr0.67 72s 118k |
| S2 | soc-17-2061.00_task-7393_v1 | F vr0.00 30s 72k | F vr0.00 42s 107k | F vr0.00 300s 316k | P vr0.75 99s 197k |
| S2 | soc-19-4031.00_task-1538_v1 | F vr0.50 32s 74k | F vr0.50 36s 73k | P vr1.00 119s 297k | P vr1.00 78s 234k |
| S2 | soc-25-4031.00_task-1702_v1 | F vr0.50 32s 73k | F vr0.50 38s 109k | P vr1.00 69s 198k | F vr0.00 300s 45k |
| S3 | S3-18618-lccr012-2023 | F 0/4 32s 89k | F 0/4 30s 74k | P 4/4 87s 190k | P 4/4 155s 191k |
| S3 | S3-19573-fl-hotel | P 3/3 75s 280k | F 0/3 30s 76k | P 3/3 138s 284k | P 3/3 113s 237k |
| S3 | S3-21830-seller-de-growing | F 0/3 30s 107k | P 3/3 78s 791k | F 0/3 96s 77k | P 3/3 144s 211k |
| S3 | S3-3508-tx-hail-ay2023 | P 3/3 68s 209k | F 0/3 38s 108k | P 3/3 209s 202k | F 0/3 132s 99k |
| S3 | S3-7371-wtg12-outage | F 0/2 30s 90k | P 2/2 72s 177k | P 2/2 138s 251k | P 2/2 127s 179k |
| S3 | S3-7380-fac1050-w44 | P 4/4 66s 127k | F 0/4 30s 89k | P 4/4 120s 231k | P 4/4 108s 216k |
| S4 | soc-15-1241.00_task-18983_v2 | F vr0.00 32s 70k | F vr0.00 38s 70k | F vr0.00 49s 92k | F vr0.00 111s 319k |
| S4 | soc-15-2051.02_task-16274_v2 | F vr0.00 30s 72k | F vr0.00 24s 47k | F vr0.00 63s 156k | F vr0.00 46s 98k |
| S4 | soc-17-2111.00_task-21880_v2 | F vr0.00 32s 133k | F vr0.00 36s 108k | F vr0.22 90s 286k | F vr0.11 62s 202k |
| S4 | soc-19-2041.00_task-1520_v1 | F vr0.00 36s 103k | F vr0.00 36s 63k | F vr0.00 119s 257k | F vr0.00 99s 408k |
| S4 | soc-19-2043.00_task-18618_v3 | F vr0.00 30s 73k | F vr0.00 26s 73k | F vr0.44 123s 433k | F vr0.00 75s 149k |
| S4 | soc-19-4061.00_task-12969_v1 | F vr0.00 30s 55k | F vr0.00 30s 57k | F vr0.50 75s 178k | F vr0.50 73s 207k |

## pick
Hero scenarios (Goal G4). Each one shows a repeatable ON>OFF flip with prg.ok on every ON leg:
1. **S3-7380-fac1050-w44** (S3, filtered aggregate over a large csv). ON passes 4/4 values in both repeats. OFF gets 1/2, and its r2 leg gives up after 30s. A strong demo of "answer from a 100k-row file you never opened".
2. **S3-18618-lccr012-2023** (S3). ON passes 4/4 in both repeats; OFF fails both (0/4). The cleanest flip in the bench.
3. **soc-19-4031.00_task-1538_v1** (S2, sibling-file lookup). ON reaches vr 1.0 in both repeats; OFF is stuck at 0.5 in both. Runner-up: soc-11-9179 (ON 0.667 in both, OFF 0).
4. (stretch) **soc-19-4061.00_task-12969_v1** (S4, cross-file join). ON reaches vr 0.5 in both repeats vs 0 OFF. This is the only S4 case with stable partial recall. Keep it as a stretch hero for the join story; it does not pass yet.

Before the S3 heroes go into a Goal, the S3 gold `table_row_rules` should key rows by labels the prompt names. With the current rules, strict grading is 0/24 even when the values are right.

Rejected:
- All of S1 (no ON gain; CIH-04 is OFF 1/2 vs ON 0/2).
- S3-3508 and S3-21830 (they flip between repeats in both arms).
- soc-25-4031-1702 (ON 1/2; r2 hit the 300s timeout).
- soc-17-2061 (ON r1 timed out).
- S4 cases other than 4061 (vr 0 or unstable).
- CIH-01/05/06/08/09/10 (out of the pool per plan decisions).

## S4 regrade, date-aware (2026-10-06, plan 79 J0 preview; 0 model calls)
The S4 0/12 above is mostly a grader bug. `cell_texts` stringifies openpyxl datetimes as "2023-10-06 00:00:00", so no date
gold value (ISO "2023-10-06") ever matched. For 4061, 16 of 32 gold values are dates, which is why vr was capped at 0.5.
Re-scored the saved finals (cj05:/workspace/.cihc79/final) with datetime -> YYYY-MM-DD; the pass rule is unchanged:
| case | OFF r1 | OFF r2 | ON r1 | ON r2 |
|---|---|---|---|---|
| 18983 | 0 | 0 | 0 (100k script cap) | 0 |
| 16274 | 0 | 0 | 0 (script cap) | 0 |
| 21880 | 0 | 0 | .33 | .22 |
| 1520 | 0 | 0 | .50 | 0 |
| 18618 | 0 | 0 | .56 | 0 |
| 4061 (task 12969) | 0 | 0 | **P 1.00** | **P 1.00** |
S4 corrected: OFF 0/12, ON 2/12. OFF's chat answer is often right (18983: 12 GL lines, $613,628.13) but it writes no joined
rows to a new sheet. ON 4061 dumps a 354-row `ctxcore` sheet, so recall is perfect but precision is poor.
Totals after the regrade: OFF 7/48, ON 20/48.  The CtxCore wins are S2 (+6), S3 (+5) and S4 (+2); S1 is level.
