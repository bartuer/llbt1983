# Retro 100-142: cj03_w3g3_orch share (114 115 117 133 141)
No new bench was run for this retro.  The evidence is the ledgers, plan MEASURED lines and git.

| plan | Goal claimed | measured evidence | verdict | code still live (file:flag, default) | keep/remove/fix | repos |
|---|---|---|---|---|---|---|
| 114 semantic_join augment h20 | 2/5 (D/E HALT) | Phase C pilot: augments bit offp 0/7 in both rounds and onx 3-4/7; fix.archive/114.offp-join-code.md | negative for offp | cdsplit.py augment options (opt-in, off by default) | close D/E as ABORT; augment code stays opt-in for the dataset builder only | CopilotDatasets, cluster |
| 115 clean spec + equality joins | 3/7 (G1 G2 G4) | m() deleted, equality-only joins, `__key`/`__all`, spec <= 1 KB cached by schema hash; G3/G5/G6/G7 not earned (askbench-eval f975056f h30.debug/115.U.md); fix.archive/115.clean-spec.md | partial win: join and spec cleanup kept, accuracy goals not reached | prg-ask.sh: PRG_ASK_NO_SPEC (unset), PRG_ASK_OUTSPEC=1, PRG_ASK_CITE_AGG=1, PRG_ASK_UNSAMPLE=1, PRG_ASK_NO_PLAN_AGG (unset), PRG_ASK_NO_VEXP_AGG (unset), PRG_ASK_BIGTABLE_CITE=10, PRG_ASK_CITE_MAX=20, PRG_ASK_VIEW=0 (+_BYTES), PRG_ASK_JOIN_ALL (unset), PRG_ASK_NO_JOIN, PRG_ASK_TERMS=1 (+_MAX=2000) | keep equality joins + `__key`; the default-ON flags fold into code; the unset/0 kill switches (NO_SPEC, NO_PLAN_AGG, NO_VEXP_AGG, JOIN_ALL, VIEW) are 141 F candidates: delete unless a ledger shows a run that set them | cluster |
| 117 spec hill climb | 3/7 (G1 G2 G6) | Y run 3 (askbench-eval 2e23b310a): aug-7 onx(spec) 14/14 vs offp 54/58; G3 (5 replans), G4 (.575 AIU > .5), G5 (h20 3/12, 1M timeouts), G7 (tune 9/14 vs offp 40/42) not met; the holdout speed-up came from sqlite joins, not the spec (fix.archive/117.onx-vs-offp-latency.md) | partial: spec is accuracy-neutral, the latency win belongs to the joins | same prg-ask.sh spec path as 115 | keep the spec path (no accuracy loss); no new flag; credit latency to the joins in the postmortem | cluster, askbench-eval |
| 133 wserver connect | DONE 5/5 | driver scores ERROR not FAIL; naa.relay.reload fix; rbcb09 bench-ready guard | kept win (reliability) | bin/bench-ready.sh guard (always on) | keep | cluster, lserver |
| 141 audit ask/ctxcore/bin2md | 1/3 (Goal 2 NOT MET 8604a605) | A: GOAL in EAEval report/w7.goal.md; B: bin2md joincand 4bbfac7 (byte-identical); D: LABEL_PREFILTER ON 5b9ba287; D.5 agg tail ON 28a975c4 (Z2 PASS 14/15); Z FAIL (no latency gain); E: CTXCORE_141E gate=FAIL; C: CTXCORE_141C byte-identical by default | B, D, D.5 = kept; C and E = no measured gain | prg-ask.sh:PRG_ASK_LABEL_PREFILTER=1; OA ctxcore-officejs.js CTXCORE_141C, CTXCORE_141E (+ tests ctxcore-apply141c/141e.test.ts); bin/bench-manifest.sh refs | keep LABEL_PREFILTER, folded into code; DELETE CTXCORE_141E (gate FAIL) and fold or delete CTXCORE_141C in 141 F | cluster, OfficeAgent, bin2md, EAEval |

## Flags handed to 141 Phase F (cj03 does the work)
- DELETE: CTXCORE_141E code, test and manifest refs (gate FAIL).  CTXCORE_141C: fold it if the default path is
  byte-identical, else delete it.
- CHECK, THEN DELETE: the 115-era kill switches PRG_ASK_NO_SPEC, NO_PLAN_AGG, NO_VEXP_AGG, JOIN_ALL, VIEW.  Delete
  each one unless an askbench-eval ledger shows a run that set it.
- FOLD (always on, drop the env read): PRG_ASK_OUTSPEC, CITE_AGG, UNSAMPLE, TERMS, LABEL_PREFILTER.
- Handed in by others: cj05 (REMOVE BYPASS_WIDE, SHEET, .bypasswide, OA MATCH FORMAT; KEEP BYPASS, ASK_MODE=auto,
  FREEZE, CHART), cj09 (DELETE PRG_ASK_SQL_BATCH + corpus.on.sqlbatch + its test; F decides bin2md --jobs), cj11
  (KEEP LABEL_PREFILTER), cj06 (WSERVER_* default 0 vs baseline 1: align with the baseline).

## What worked / what cost too much / never again
- Worked: equality-only joins with `__key` (115), which gave the real latency win in 117.  A small x1 touched-case gate
  (141 Z2) gave a clear answer cheaply.
- Cost too much: 117 hill-climbed the spec for 7 goals when the measured gain came from the joins.  114 needed a
  pilot to show that offp did not bite; the pilot should have come before D/E were authored.
- Never again: an env flag that has no gate result attached.  Every 141 lever that measured flat (C, E) stayed in
  code as a flag, and every later bench had to carry it.  Remove or fold a lever in the same plan that measures it.
