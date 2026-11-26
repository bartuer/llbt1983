# Retro 100-142: cj05_106_orchbak (worker + backup orch; owns no plan in the partition)
No new bench was run for this retro.  The evidence is the plan :verified: lines, the room done posts and git.  These rows are
inputs for the owning orchs (117 -> cj03, 107 -> cj02, 106 -> cj10).  They are not a second verdict.

| plan | Goal claimed | measured evidence | verdict | code still live (file:flag, default) | keep/remove/fix | repos |
|---|---|---|---|---|---|---|
| 107/A (worker) | A 4/4 | cluster 98e20365 sql-lint.jq + prg-ask.sh --lint-sql; master.r0 4447 bundle + 687 stmts -> 1 NUMTEXT | kept win (audit tool, model-free) | prg-ask.sh --lint-sql (opt-in), jq/sql-lint.jq | keep | cluster |
| 117/F (worker) | F.1/F.2 | cluster 73048a14 (cd25 vexp __all total agg), bin2md 27ecc60 (cd12 __all views keep __key twins); 117.F3 0/2 FAIL | kept win | prg-ask.sh: PRG_ASK_NO_VEXP_AGG (unset = new path; 1 = old) | remove PRG_ASK_NO_VEXP_AGG in 141 F (old-path toggle, new path verified) | cluster, bin2md |
| 117/G (worker) | G 3/3 | room done 7da3c3; cluster 6edbc18a + OA d06a7126bfd; 117.Q 4/5 PASS (cd24 owned by 118), R 0/5, F3 0/2; then Y3 onx(spec) 14/14 vs offp .93 vs no-spec 11/14 (askbench-eval 2e23b310a) | kept win | jq/plan-on-agg.jq $spon (= --argjson spec 1 when SPECHINT is non-empty, AND dbc != null): fragment family UNION, __num aggs, __dt joins, tree-only keys, per-fiscal-year SUM OVER cols; prg-ask.sh full-table DBC | keep; spec-off byte-identical (3 fixtures).  Fix: the cd06/cd12/cd18 Q passes were model-free stub replays (<qid>.zz117G); only Y3 is a real-model measure. | cluster, OfficeAgent |
| 106 / 107 backup orch | -- | watchdog takeovers 10-18 (primary cj08_67_D STALL 31-72m) | neutral | none | keep the backup-orch role, but see "never again" | cluster |

## Flags handed to 141 Phase F (cj03)
- REMOVE PRG_ASK_NO_VEXP_AGG (73048a14): an old-path escape hatch.  The new path has been measured since.
- KEEP the plan-on-agg $spon block (6edbc18a).  It is the measured Y3 spec win and has no env flag.  It is gated only on SPECHINT + dbc.
- KEEP --lint-sql (opt-in, no default-path cost).

## What worked / what cost too much / never again
- Worked: model-free replay gates (a saved leg + a stub LLM + a gate.py substring/shape check), together with an md5
  byte-identity check of spec-off output on saved jq fixtures.  Every fix was proven without bench tokens before Y measured it once.
- Cost too much: cd06 alone needed 4 stacked root causes (date formats, partial DBC, a spurious `on` key, missing yearly totals).
  Each one surfaced only after the previous fix.  A per-gold-value "where does this number come from" trace up front would
  have found all 4 in one pass.
- Never again: leave a G fix uncommitted while Y waits on it (117 audit 17:40Z flagged G.1 "still uncommitted on cj05").
  Also never route a wave note to a backup session by box name (the 10-29 c00_wave w6 note had to be relayed to cj05_w3g5).
