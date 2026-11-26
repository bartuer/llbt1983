# Final gate: the integrate-phase result command (plan 153)

Code: EAEval `src/evnlocal/` (w7_z.py exit code + 1-3 `--w6` runs landed in b8a4081de4).
Zero bench: both commands only read ledgers under /workspace/askbench-eval.
HARD RULE: the gate is accuracy only. `lat_beat` is printed but never decides the exit code.

## 1. Touched cases x1 (every 144-152 integrate)

```sh
cd /workspace/datasets/EAEval_Codebase/src/evnlocal
python3 w7_z.py $A/RUN [$A/FLIPRUN] [--w6 R1 [R2 [R3]]]   # rc 0 iff gate=PASS
```

- RUN is the x1 iter on the touched cases. The default `--w6` is w6final r1-r3. Pass 1-3 runs to compare against fewer.
- Per case, w6 = the PASS fraction over the `--w6` runs.
  REGRESS = w7 FAIL where w6 >= 2/3. GAIN = w7 PASS where w6 <= 1/3.
- **PASS** = `REGRESS 0` and w7 passes >= the w6 mean passes on the same set - 1. The line reads `Z7: gate=PASS`, rc 0.
- **Flip-rerun rule.** On REGRESS the script prints `flip rerun CASES=...`. Rerun exactly those cases x1 once
  (`--only CASES --repeat 1`). Then gate again with both iters, `RUN FLIPRUN` (the later run wins per case).
  If a case is still FAIL, that is a HARD RULE FAIL: rc 1, and the integrate does not land.
- In an integrate `:test_tool:`, use the rc: `python3 w7_z.py ... && echo Z-PASS`. No text grep is needed.

## 2. The optional full 161 xN (plan 144 only, after 145-153 land)

```sh
python3 w6_z137.py BASELINE RUN1 [RUN2 ...] [--strict KIND|all]
```

This compares against cloud61 per kind, with a paired bootstrap. `--strict` (plan 149) adds the per-run bar
`STRICT: KIND r1=P/n(lo) ... cloud=C met=yes|no`, where met = every run > C and every lo > 0.

## Replay evidence (2026-11-01, 0 model calls)

| ledger                               | output                                         | rc | written verdict |
|--------------------------------------|------------------------------------------------|----|-----------------|
| 141F w7zf.r1 + w7zfflip.r1           | `33 PASS vs w6 mean 31.3 \| REGRESS 0 GAIN 1`  | 0  | PASS            |
| w7z3.r1                              | `95 PASS vs w6 mean 94.3 \| REGRESS 4 GAIN 1`  | 1  | FAIL            |
| 142Z w142z.r1 `--w6 w6final.r1` only | `47 PASS vs w6 mean 47.0 \| REGRESS 2 GAIN 2`  | 1  | FAIL            |
