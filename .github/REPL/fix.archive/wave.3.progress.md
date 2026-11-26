# wave 3 progress -- does onx beat offp? (2026-10-24T15:45Z, w3g6 orch, 0 model calls; af03 regrade + cost 16:05Z)

User question 15:38Z: "G1 hc3b.44, G2 af03.42, G3 wide, G4 aug-7 ... now we have 44 + 42 + 19 + 1 = 106 cases
total onx beat offp?"  Answer: **no.**  106 is the size of the case pool (44 + 42 + 19 h20 [12 holdout + 7 aug] + 1
wide).  It is not the number of cases where onx beats offp.  On the pool, onx and offp PASS about the same count.
Every number below is copied from the plan or archive file named in the "source" column.

## Per set (best measured onx run vs the offp baseline on the same cases)

| set | n | offp PASS | onx PASS (run) | onx > offp? | source |
|---|---|---|---|---|---|
| hc3b | 44 | 14 (r0) | 17 (c123); r0 onx 12, c118 14 | yes, +3; but 2 r0-onx PASS lost (cc62 grader, f125 apply-pass gate) -> 123 G3 MISS | 118 / 123 Goal, 123.hc3b.followup.md |
| af03 | 42 | 34 (r0, regraded 124 G.3) | 29 (c1, regraded); r0 onx 22; c2 partial 22/35 | **no, -5** (was 24 vs 28 before the regrade) | 121 Goal, askbench-eval 07a1bc2ce |
| h20 holdout | 12 | rate .64 | rate .83 / .88 | yes, ~+2.5 cases, ~27 % lower wall | 119.audit.md G5 cause table |
| h20 aug-7 (tune) | 7 | rate .93 | rate .57 | **no, ~-2.5 cases** (cd12, cd18, cd25) | 119.audit.md G5 #4 |
| wide (mrr_variance) | 1 | af 13/13, 4 fix rounds | af 13/13 in 1 round (115 V.3; T leg 1 c03: spec 13/13, 231 s) | tie on accuracy; onx wins on rounds | 115 V.3, 115 T (running) |
| wide100k turns 2-3 (120.Z) | 8 | 4/8, 151 s, 7.50 AIU | 4/8, 128 s, 6.35 AIU | tie on PASS; onx faster + cheaper; cd24 onx 0/4 vs offp 3/4 | 120 Z RESULT |

Pool PASS (h20 rates x n): onx ~17 + 29 + 10.3 + 4 + 1 = **~61** vs offp 14 + 34 + 7.7 + 6.5 + 1 = **~63**
-> parity.  onx wins on hc3b, the holdout and wide cost.  offp wins on af03 and aug-7.

## Latency and token cost, onx vs offp (r0g, same cases, 2026-10-24T15:50Z)

The ledger `tok` field is null, so the token counts below come from the `session.shutdown` event of each trace
(`modelMetrics.usage`, `totalNanoAiu`; AIU = nano / 1e9).  170 traces were collected from c00 c01 c02 c04 c05
c06 c14 c17.  r0g is the only cycle with both arms.

| set | arm | PASS | wall med / p90 / sum (s) | calls med | input tok med | output tok med | cache-read % | AIU med / sum | AIU per PASS |
|---|---|---|---|---|---|---|---|---|---|
| af03 | onx | 22/42 | 120.8 / 194.3 / 5360 | 7 | 183k | 2.1k | 38 | 9.12 / 417 | 19.0 |
| af03 | offp | 34/42 | 132.6 / 191.9 / 5640 | 5 | 206k | 3.1k | 36 | 7.00 / 379 | **11.2** |
| hc3b | onx | 12/44 | 89.2 / 182.2 / 4705 | 7 | 151k | 1.1k | 42 | 8.50 / 378 | 31.5 |
| hc3b | offp | 14/44 | 87.4 / 224.9 / 4824 | 4.5 | 135k | 1.6k | 37 | 4.97 / 279 | **19.9** |

- Latency is about the same: medians are within 10 % and total wall time is within 3-5 %.  hc3b offp has a
  slower tail (p90 225 s vs 182 s).
- onx makes about 2 more model calls per case and pays +30-70 % AIU per case.  Each extra call re-sends the
  context, even though onx writes fewer output tokens.  Cost per PASS is 1.6-1.7x that of offp.
- onx cost is a lower bound.  The `prg-ask` plan call (`prg-llm.sh`, about 1 per ask) is not counted:
  `PRG_LLM_USAGE_LOG` was not set in the bench.  hc3b is missing 1 trace per arm.
- Fix for the next runs: set `PRG_LLM_USAGE_LOG` in the bench env, and have the ledger writer fill `tok` from
  the `session.shutdown` event.

## The user's reading per group vs measured

| group | user reading | measured |
|---|---|---|
| G1 hc3b | onx > offp | holds on the count (17 > 14), but no-loss is not met: 2 r0-onx PASS lost |
| G2 af03 | working | still behind after the 124 grader fix: 29/42 < 34/42 (both arms moved up) |
| G3 wide | onx > offp | tie on PASS, onx wins wall/AIU/rounds.  Open: the sample-as-data fix (115 S) re-gate = 115 T |
| G4 aug-7 | really hard | yes: .57 vs .93.  The causes are named (bin2md cd18 fixed 8b5e40a, cd12 117 S.4, cd25 apply) |

## What would move the pool
1. af03 (-5): 121 c3 ask fixes (the 124 grader fix landed and moved both arms).  This is the largest gap.
2. aug-7 (~-2.5): re-run on bin2md >= 8b5e40a (cd18) with >= 4 rounds.  cd12 / cd25 go to 117.
3. hc3b losses: apply-pass gate on raw-row writes (123 lesson 1).
4. The 119 G.3 contract leaks are posted (113 L, 115 R, 116 E).  G-02 over_budget/hint is 33 FAIL rows across h30.debug.

Caveat: the h20 holdout and aug-7 counts are rate x n from 2-round means, not integer PASS counts.  The sets were
measured at different stack SHAs.  This is a status snapshot, not an ablation.

## 18:00Z update (w3g6): sync + failed-bench audit
Pins: ssg 1519e38, bin2md 944e28f, OA 8e4e008 (cluster ac581743). The fleet is READY 18/31; the outliers are listed in wave.3.fail.audit.md.
The G3 loss causes are F1-F6 in fix.archive/wave.3.fail.audit.md, and 115 Phase U is posted. G2 and G4 were routed to the 124 Z and 117 G/Y orchs.
