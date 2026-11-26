# 169 D bucket e -- infra/noise rerun of 5 cases on D12 x2 (cj07, 2026-11-13)

Task 20261113T001441Z-57c4c7 (from cj04_w3g4_orch). `room next` printed none (needs.box cj03 gate), so per the orch it ran on cj07.
No prompt change: this is a rerun, so the verdict reports noise vs real, not a text KEEP.

## Base (verified before and after; restore = deploy.sh 166.legs/deliverable.D9.liquid)
- FG `_failure-guidance.liquid` fc265db1b85f539d7d39bbcac5eca602 (= 166.legs/fg.D12.liquid)
- `_deliverable.liquid` a1233a913dbc4d60414917abf3526938 (= 166.legs/deliverable.D9.liquid)
- flights: EnableMinimizeToolCalls, OfficeJsReliabilityGuidance, OfficeJsFailureGuidance (D12); ssg_agent 2a7d01f; OA 0a31c85
- run: `ONLY_IDS=collection-coverage_50,moonshot-basic_178,moonshot-basic_2,moonshot-basic_4,moonshot-basic_90 launch.sub.sh Be-rerun '<D12 flights>'`
  tag dshc192.sub.Be-rerun, /workspace/ssg-sim/pair_dshc192.sub.Be-rerun_2026-11-13T022213Z@cj07 (02:22-05:28Z)

## Per case (final ledger row per rep; D12 = full-192 dshc192.D12, sub.D12 = cj03 subset)
| case | D12 r1/r2 | sub.D12 r1/r2 | Be-rerun r1/r2 | legs hitting the 600 s poll TIMEOUT | read |
|---|---|---|---|---|---|
| collection-coverage_50 | FAIL/FAIL | FAIL/FAIL | PASS/PASS | 0 (r2: 1 infra.pane_connect retry, then PASS) | infra noise: passes when the pane connects. Close. |
| moonshot-basic_178 | FAIL/PASS | PASS/FAIL | PASS/FAIL | 0 | judge noise: 1 of 2 in every run (advice-only answer). Close as noise. |
| moonshot-basic_2 | ERROR/ERROR | - | FAIL/FAIL | r1 4 of 5 legs, r2 0 of 1 | timeout is real and repeatable (below); when it finishes it FAILs |
| moonshot-basic_4 | FAIL/FAIL | - | FAIL/ERROR | r1 2 of 3, r2 6 of 6 | same timeout; r2 still ERROR after 6 tries |
| moonshot-basic_90 | FAIL/ERROR | - | FAIL/FAIL | 0 | real FAIL (the D12 r2 ERROR was transient) |

pass r1+r2: Be-rerun 3 (2+1) vs D12 1 (0+1) on these 5.  ojs/case: Be-rerun 4.70 (r1 5.60, r2 3.80) vs sub.D12 2.81 (34 cases, not the same set; not comparable).

## Root cause of the _2/_4 timeouts (not random infra)
The agent calls `enterprise_search` (Substrate, entityType file/people) many times, and every call hangs for the full 300 000 ms
(`RetrievalError: Search request timed out after 300000ms`) before the 200 x 3 s = 600 s wserver poll (WSERVER_POLLS) gives up.
Per leg, from traces/*/aserver/*/officeagent.log:
- moonshot-basic_2: 32-212 enterprise_search log lines, 3-27 300 s timeouts per leg
- moonshot-basic_4: 44-120 lines, 3-18 300 s timeouts per leg (all 6 r2 legs TIMEOUT)
- the 3 other cases: 6-12 lines, 0 timeouts (except _90 r2: 9 timeouts, but it still finished in 194 s)
The queries ask about people/teams ("work with the vice presidents...", "send them an email..."), so the model searches the
M365 people/file corpus, which the bench tenant cannot serve.  Rerunning does not clear it.

## F.2 status
F.2 cannot reach 0 ERROR by rerunning: _2 now finishes (FAIL), but _4 stays ERROR in r2.  Fix belongs to the 169 orch
(harness/flight, not a bucket prompt change): either turn off enterprise_search for the dshc bench lane, or shorten its
300 s timeout so a leg fits in the 600 s poll.  Raising WSERVER_POLLS alone only converts ERROR into a slow FAIL.

VERDICT Be NULL pass=3 base=1 ojs=4.70 base=2.81
