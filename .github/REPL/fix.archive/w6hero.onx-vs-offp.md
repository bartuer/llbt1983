# w6 hero pick: onx vs offp on the 8 hero cases (quality, time, where onx time goes)

orch c00_wave, 2026-10-30.  0 model calls; numbers recomputed from `cli eval --ls` rows and
c17:/workspace/ssg-sim/pair_w6hero{,2,3}_*/r{1,2,3}/{offp,onx} (response.json durationMs,
frontend *.trajectory.json counts, aserver events.jsonl tool.execution_start).

## Data
| run | started (Z) | model | cases | OA |
|---|---|---|---|---|
| rbcb09.w6hero  | 10-29 05:37 | 5.6-sol-dev | 8 (first hero pool) | bdb9d30 |
| rbcb09.w6hero2 | 10-29 09:20 | 5.6-sol-dev | 8 (= hero3 set), r3 aborted after 1 case | 5d233bd |
| rbcb09.w6hero3 | 10-29 10:09 | 6.1-sol     | 8 (analyze-data 209/411/484/505/70/76, ids-queries 16/32) | 5d233bd |

All runs: wserver binding, AL eef287f8c, CD c1a8470637, box c17.  hero3 fed plan 09 (hero5 frozen 11:00Z).

## 1. Quality: a tie
| run | offp r1/r2/r3 | onx r1/r2/r3 | offp sum | onx sum |
|---|---|---|---|---|
| w6hero  (5.6-sol-dev) | 4 / 4 / 3 of 8 | 3 / 4 / 3 of 8 | 11/24 | 10/24 |
| w6hero2 (5.6-sol-dev) | 4 / 6 / abrt   | 4 / 4 / abrt   | 10/16 | 8/16  |
| w6hero3 (6.1-sol)     | 8 / 7 / 8      | 8 / 8 / 8      | 23/24 | 24/24 |

- The model, not the arm, decides the score: 6.1-sol ~8/8, 5.6-sol-dev ~4/8 on the same 8 cases.
- onx vs offp is within 1-2 cases on every run: no quality gain from onx on the hero set.
- The hero set is selected partly because 6.1-sol passes it, so 8/8 is by construction; the
  fair onx-vs-offp quality test is w6final (161 cases x3, onx 78-81 %) and wave 6 (plan 137).

## 2. Time: onx is slower (per-case answer durationMs, not pair wall clock)
Pair wall spans per arm look equal (~886 vs ~918 s on hero3) because both arms run side by side
on one clock; the per-case `durationMs` in each response.json is the honest number.

| run | offp sum r1/r2/r3 (s) | onx sum r1/r2/r3 (s) | onx vs offp |
|---|---|---|---|
| w6hero  | 852 / 901 / 663 | 836 / 1068 / 768 | +10 % |
| w6hero2 | 679 / 587 / -   | 771 / 793 / -    | +24 % |
| w6hero3 | 366 / 352 / 351 | 624 / 573 / 604  | **+68 %** |

w6hero3 per-case median (s), offp -> onx: 209 39->66, 411 61->66, 484 42->67, 505 35->59,
70 38->77, 76 59->83, ids16 40->98, ids32 44->82.  onx is slower on all 8 cases; mean
~+25 s per case (~45 s -> ~75 s).  Biggest gap on the ids-queries cases (+40..+60 s).

## 3. Where onx time goes (w6hero3, 24 case-runs per arm)
| per case | offp | onx |
|---|---|---|
| frontend sessions (trajectory.json) | 1.04 | 1.96 |
| office.execute (execute_script) | 18.7 | 44.6 |
| aserver tool calls | excel_interact_document 50, skill 9 | bash 52, excel_interact_document 29, skill 24 |

onx runs a second front-end session per case and ~2.4x the execute_script calls.  These match
the onx design: an **ask** step, then **SQL query** work (the bash calls), and a **retry**
when the first pass is not accepted.  offp answers in one session with the Excel tool.

## 4. Verdict
- On the 8 hero cases onx = offp on quality and is slower (+68 % answer time on 6.1-sol).
- The ask + SQL + retry pipeline costs ~25 s per case and buys nothing on this set, because offp
  on 6.1-sol already passes 23/24.
- Where onx can pay: cases offp fails (see 117.aug7-onx-beats-offp.md, 117.onx-vs-offp-latency.md
  for S5 business cases where onx was faster).  Cheap next step: skip ask/SQL when the question
  is already clear, and do not retry a first pass that already verifies.
- Do NOT move to 5.6-sol for onx: it halves the score (~4/8) and is ~25 % slower than 6.1-sol.
