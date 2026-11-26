# Retro 100-142: c02_112_orchbak share (112)
No new bench was run for this retro.  The evidence comes from the plan's MEASURED/ORCH lines, the
askbench-eval ledgers, fix.archive/112.h20.md and git.

| plan | Goal claimed | measured evidence | verdict | code still live (file:flag, default) | keep/remove/fix | repos |
|---|---|---|---|---|---|---|
| 112 h20 split semantic join | DONE 5/5 (A 2/2, B 4/4, C 3/3, D 1/1, E 2/2; E.3 moved to 113) | A: cdsplit ed0e91b7, cd16 VERIFY ok, byte-identical re-run. B: askbench-eval 04320dc6 h30.debug/112.pilot.md (off 0/2 = no split files reached the arm; onx cd16 PASS, cd10 .88). C: DS cddab09 h20 = 19 tests, PIN_DS 343bda1->cddab09 (64cb7327). D: h112e1 (askbench-eval ee8343d89) offp 10/19, onx 14/19, n=1. E: 112.h20.md (cluster 3496d684, 213557af): semantic-join 0 of 14 FAIL rows; apply/infra 8/14 | instrument = kept win (h20 became the bench for 113: onx 17/19 h113e7 vs offp 15.7/19 mean, and the base for 114 h20b). Hypothesis "semantic join is the top cause" = refuted (0/14). Header-only fuzz does not hide a join, because key values stay identical (jaccard 1) | .github/skills/askbench/cdmine/cdsplit.py (offline, 0 model calls, no bench flag; env H30C = default h30c path; --aug added later by 114, default none = 112 output byte-identical); cdmine/h20play.py (pilot layout + rule-7 query rewrites); DS h20/ suite dir. Neither is on a runtime or bench path | keep all three (offline, deterministic, nothing to remove in 141 F). fix: the 112 Goal line "h20 on every bench box" now holds only through PIN_DS (c1a8470 contains cddab09), so there is nothing extra to ship | cluster, CopilotDatasets, askbench-eval |

## Flags handed to 141 Phase F (cj03)
- None.  112 added no runtime or bench flag or env.  The only knob, cdsplit `--aug`, belongs to 114 and is
  inert by default (cj03 owns that row).

## What worked / what cost too much / never again
- Worked: the tool was 0-model and deterministic (A), and a reassembly proof shows the gold is unchanged.  The
  2-case pilot ran before the 19-case run.  A bin2md probe (MEASURED, pdf = 0 cells) ran before any bench.
  Together these made the "no, it is apply/infra" verdict cheap and trustworthy.  That verdict sent the effort to
  113 (apply waste), and 113 gained the most on h20.
- Cost too much: the pilot ran arm `off` (no file paths) instead of `offp`.  It produced a 0/2 that looked like a
  join failure, and that cost a B.4 user interrupt to resolve.  Separately, the plan was never flipped after D and E
  were done (2026-10-20); cj05 re-verified it on 2026-10-24.
- Never again: build a hardness suite on a guessed failure mode without first checking that the perturbation
  removes the signal.  Here the key values stayed identical, so header fuzz could not make the join hard.  114 then
  had to add value and type augments.  Also: name the arm in the :test_tool: (offp, not off), and flip the plan in
  the same commit as the done post.
