# Wave retro B: the bench and grader forest, waves 3-6 (cj08_w3g7_orch, 2026-10-30)

Spec: fix.archive/wave-retro.spec.md part B (@55e7e7bb).  Part A (counts) is wave-retro.count.md;
part C folds both into postmortem.md.

**Bottom line.** We had 8 bench names and 6 graders.  Only one pair, rbcb09 graded by EVN-local, has a
cloud 6.1 reference on the same cases, and that pair is the one that moved the wave Goal: 137 Z beat
6.1 overall and on ojs and plan.  The h105 lineage (hc3b / af03 / h19 -> h105, tags c125 / c126) took
waves 3-4 and ended in NOGO or MISS.  The grader-learning repo (07) ended in REJECT.  Next wave: **one
bench = rbcb09 paired-146, per kind.  One grader set = EVN-local, pinned.  Decide only outside the
W6B noise band.**

## 1. Benches: what decision each one drove
Iteration dirs since 10-23 are counted in /workspace/askbench-eval (one dir = one arm or run).

| bench                                                                                            | size   | waves / plans               | dirs                 | decision it drove                                                | verdict                                                                                                           |
|--------------------------------------------------------------------------------------------------|--------|-----------------------------|----------------------|------------------------------------------------------------------|-------------------------------------------------------------------------------------------------------------------|
| af03 (finbench etc.)                                                                             | 42     | w3: 121, 124                | 15                   | onx > offp: c3 37/41, c3r2 38/41 vs 34/41                        | MET, but the grader (rule03) was fixed mid-climb (124 G1) and every run was regraded                              |
| hc3b                                                                                             | 44     | w3: 123, 125                | 10                   | climb onx >= 19/44                                               | MISS (17/44, 18/44).  Each step was 1-2 cases, inside the 1-run SD                                                |
| h19 / h20a7 (S5 cd)                                                                              | 19 / 7 | 114-119, 126                | 30                   | spec / ask quality, 3/7 ceiling                                  | no climb signal; turned into a wall-time set                                                                      |
| h117wide, 115t/uv/v2                                                                             | wide   | 115-119                     | ~40                  | wall time / SQL path                                             | latency decisions only, not pass rate                                                                             |
| h105 = hc3b 38 + af03 42 + h19 19                                                                | 99-105 | w4: 126, 129, 130; 07, 09.3 | 13 (+c125/c126 tags) | unify graders (126 G0), hooks (129), climb (126 G4), hc (09.3 H) | 126 G4 open; 129 NO (0/46 hook-preventable); **09.3 HC NOGO**: gap +12.7 pp, CI [+4.7, +21.3], low end < .10 band |
| finbench, c125, c126                                                                             | --     | --                          | --                   | not benches: a source dataset and two iteration tags             | naming noise                                                                                                      |
| **rbcb09 RB 83 + CB 91** (161 unique tests, 146 paired with cloud: assert 43 / ojs 43 / plan 60) | 161    | w5-w6: 131-137              | 114                  | the Goal: beat 6.1 per kind                                      | **137 Z x3: 129 / 130 / 126; paired ALL +4.9; ojs +.015; plan beyond band; assert -0.33 (missed)**                |
| hero5 / w6hero (c17)                                                                             | 5-8    | w6                          | 11                   | single-lever smoke before an x3 run                              | useful as smoke, never a decision                                                                                 |

## 2. Graders and measured agreement
| grader                                                                                                          | used for                                 | measured agreement                                                                                                                                                                                                  | keep?                                                           |
|-----------------------------------------------------------------------------------------------------------------|------------------------------------------|---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|-----------------------------------------------------------------|
| **EVN-local** (positional rule, judge pinned dev-gpt-61-sol, T=1.0; OfficeJS via wserver; assert deterministic) | rbcb09 w5-w6, h105 regrade (07 A1), 09.3 | vs stored EVN 10/10 (07 A2); stored vs local .98; rejudge x5 on 20 plan finals: plan flip .10, Fleiss kappa .91, ojs/assert flip 0 (09.3 J; the ABCD-null flip would be .76); OfficeJS reuse 127/139 = .914 (07 C3) | **KEEP**: the one grader                                        |
| cloud 6.1 stored verdicts                                                                                       | reference side of every paired delta     | mix model: LOO mae 2.6 pp over 11 builds (09.3 C1)                                                                                                                                                                  | KEEP, as reference only                                         |
| rule03 (af03 deterministic)                                                                                     | 121/124                                  | changed mid-climb; r0/c1/c2 regraded (124 G1)                                                                                                                                                                       | CUT: a grader edited during a climb                             |
| hc3b_judge / our LLM judge                                                                                      | 123/125                                  | vs EVN stored 4/7 on EVN's own finals (126 B.3f)                                                                                                                                                                    | CUT                                                             |
| CER model-free gold v2 (130)                                                                                    | h105 unify (126 G2)                      | af03 21/29 kept, agree 99.44% vs EVN (126 B.2); hc3b needed a disagreement list                                                                                                                                     | CUT for climbing; it covers only the cases it was calibrated on |
| 07 v4 learned model-free (v2 + facts + C1-C3)                                                                   | 07 D                                     | C1 chat .80, C2 layout .79 per check; **D2 REJECT**: gold-HOLD AUC gain -0.002, CI [-0.090, +0.086]                                                                                                                 | CUT: the grader-learning line is closed                         |

## 3. What was redundant or noisy
- **Noise band (09.3 W6B)**, same pin, k=2: per-kind flip assert .070, ojs .093, plan .067.  1-run SD
  per kind is 1.2-1.4 cases; the 2-SD band at x3 is +/-1.4 to 1.6 cases.  Across pins, flips rise to
  .137, so never compare runs on different pins.  Most w3 hc3b "steps" (+1/+2) sat inside this band.
- **Judge band**: plan-kind flip .10 (about 6 of the 60 paired plan cases).  The judge is not a dice roll
  (09.3 A2: split-half r .82 vs null -.01).  Cloud plan variance is mostly agent variance across
  builds (within-model share .80).
- **Pooled numbers**: RB 70% vs CB 81% is mostly kind mix (+3.5 pp) plus per-kind rate (+6.6 pp)
  (09.3 C1).  A pooled number alone misleads, so report per kind with n and CI.
- **Redundant lineage**: 4 bench names over the same 99 cases (hc3b, af03, h19, h105) plus the c125
  and c126 tags.  Each wave re-unified graders (126 G0, 130 CER) instead of climbing.
- **07 grader learning** (EAEval, 279 commits since 10-23 shared with 09.3): its useful outputs were
  EVN-local itself (A1/A2), the noise ceiling (A3 = 09.3 J), and the "do not climb plan against the
  judge" ruling (09.3 HC/H2).  The learned grader (v4) was rejected.
- **No-grader rows**: 9 "none" cases (VLLM-only) were dropped in 132B.  RB/CB is 83/91 graded without VLLM.

## 4. Recommendation for the next wave
- **ONE bench: rbcb09 paired-146** (RB+CB, cloud 6.1 reference on the same cases).  Report per kind
  (assert 43 / ojs 43 / plan 60), pin the suite with bench-manifest, and re-pin bin2md 5e00446 on all
  boxes before the run (open DRIFT).  Use hero-size subsets for smoke only.
- **ONE grader set: EVN-local, pinned** (dev-gpt-61-sol judge, positional rule, OfficeJS via wserver,
  deterministic assert), with cloud 6.1 stored verdicts as the reference.  No new graders and no
  grader edits during a climb.
- **Decision rule**: a lever counts only if its per-kind delta is outside the W6B band on the same pin.
  Use k=2 to accept a lever, x3 for the final.  Plan kind also needs a lead > .10, the judge band.
- **Cut**: h105 / hc3b / af03 climbs, CER and v4 graders, the c1xx tags, and hero runs as evidence.
- **Next targets** (from the 137 Z losses, not a new bench): assert -0.33 (pig10 grounding, 134),
  ojs fhb61 / rwt7 / sv502 (135).
