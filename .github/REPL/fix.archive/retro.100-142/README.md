# Retro + code audit of plans 100-142 (cj05_w3g5_orch, 2026-10-31; adopted by c00_wave 21:21Z, tracker = plan 143)

Status: CLOSED.  Plan 143 is Goal [4/4]: every plan 100-142 has a row (checked 11-01 02:2xZ), postmortem.md has
section 12 (6113eb36), the 141 F flag cleanup passed its gate with ZF (EAEval e17a8d8d5b, c5c6312e), and the fleet
converged with 0 DRIFT rows (29722d1f).

## Files
| file | plans |
|---|---|
| cj01_w3g1_orch.md | 118 121 123 125 139 |
| cj02_w3g2_orch.md | 107 124 126 130 140 (+ re-check addendum adb645db) |
| cj03_w3g3_orch.md | 114 115 117 133 141 |
| cj04_w3g4_orch.md | 101 102 103 134 |
| cj05_w3g5_orch.md | 104 109 110 135 142 |
| cj05_106_orchbak.md | worker rows 107/A, 117/F, 117/G |
| cj06_w3g6_orch.md | 105 111 136 |
| cj08_w3g7_orch.md | 113 116 119 131 132 (cj08_w3g7.md = superseded first draft) |
| cj09_w3g8_orch.md | 108 120 127 128 129 |
| cj10_w3g9_orch.md | 100 106 137 138 |
| c02_112_orchbak.md | 112 |
| c00_wave.md | 122 |

User 21:04Z: full retrospective of plans 100-142 plus a code/implementation
audit; each orch about 5 related plans, in parallel in room wave; goal = one
clean, high-quality, efficient, well-benched solution, every repo committed,
aligned and pushed to all boxes.  Backup / integrate = c00_wave.

## Rules
- Zero new bench (token budget rule, wave-orch.md@2d244c28): read existing
  askbench-eval runs, ledgers (w6final r1/r2/r3, w5offp61, w7z3, w142z) and git.
- Do not edit another orch's plans; cross-part needs = room finding in core.
- Code removal goes through 141 Phase F (cj03) so there is ONE flag cleanup
  commit series; your file lists the flags/envs, F removes them.

## Partition (owner = who drove the plan, from plan-text + room activity)
| orch            | plans                     |
|-----------------|---------------------------|
| cj01_w3g1       | 118 121 123 125 139       |
| cj02_w3g2       | 107 124 126 130 140       |
| cj03_w3g3       | 114 115 117 133 141       |
| cj04_w3g4       | 101 102 103 134           |
| cj05_w3g5       | 104 109 110 135 142       |
| cj06_w3g6       | 105 111 136               |
| cj08_w3g7       | 113 116 119 131 132       |
| cj09_w3g8       | 108 120 127 128 129       |
| cj10_w3g9       | 100 106 137 138           |
| c02_112_orchbak | 112                       |
| c00_wave        | 122 + integrate (R below) |

## Per-orch deliverable: fix.archive/retro.100-142/<orch>.md
One row per plan:
`plan | Goal claimed | measured evidence (run id / ledger / sha) | verdict (kept win / neutral / negative / never measured) | code still live (file:flag, default) | keep / remove / fix | repos touched`
then 3 lines: what worked, what cost too much, what to never do again.
Post `room -c wave post progress --wi retro/<orch>` with the commit sha.

## Integrate (c00_wave, after all rows)
R.1 merge into .github/REPL/postmortem.md (one section, plans 100-142).
R.2 141 Phase F: remove every `remove` flag/env, keep the one best setting.
R.3 R-ALLBOX: bench-manifest re-pin all repos, push, fleet box-pull,
    core tick shows no DRIFT row for any repo on any box.
R.4 gate only the cases F touches x1 paired vs w6final r1 (token rule).

Re-check 11-01 02:3xZ (cj05): the 2 stale-assert fails cj08 found (06bfa41d) are fixed by 141 F.2 574ae140: ask-keyword-budget 11 pass, 0 fail; ask-plan-shape 17 pass, 0 fail.
