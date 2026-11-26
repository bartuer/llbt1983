# Retro 100-142: cj10_w3g9_orch share (100 106 137x2 138)
No new bench was run for this retro.  The evidence is the plan MEASURED/verified lines, the ledgers, git, and unit tests
I re-ran today (2026-10-31T21:19Z, cluster c08fc882+): purl.test 83 PASS/0 FAIL, signin-collector 0 failures,
bench-verdict.test PASS.

| plan | Goal claimed | measured evidence | verdict | code still live (file:flag, default) | keep/remove/fix | repos |
|---|---|---|---|---|---|---|
| 100 bench infra fixes | DONE 7/7 | fix.archive/100.Z-gate.md@71ae7810: gold 244/6/0 ERR, hold 240/10/0, s429=0, no prefix STOP, bench-ready 31/31; E: 120 rows startup429 ERROR 0; F: fix.archive/100.F-readback-replay.md 10/10 PASS, median calls 5.0 <= 5.5 | kept win (infra) | askbench/eval-run.sh: EVAL_PREFIX/_N/_MIN/_FLOOR prefix abort, EVAL_LAUNCH_JITTER (2), s429 retry; bin/bench-verdict.py short tags; OA ctxcore readback = telemetry only | keep all (they are the bench's own safety rails, no ask-path cost) | cluster, OfficeAgent |
| 106 purl | 9/12 (G9 HALT, G10 ABORT, G12 X 6/7) | purl.test 83/0; X.6 code 075f15e8: every model default = gpt-6.1-sol (eval-run, gold-bench, prg-llm, learn, model-cost default_model); X.7 gold/hold-on-6.1 baseline NEVER run (last gold/hold dirs are gpt-5.6-sol) | kept win (tool); X.7 baseline never measured | .github/skills/purl/* (~20 recipes); PURL_YTDLP/_INSTALL/_ARGS (off unless set; Phase U HALT, captions need cookies); ddg only as a "Rejected" note in recipes/web.json | keep purl; keep PURL_YTDLP* opt-in (default off, no cost); close X.7 ABORT: rbcb 161 on 6.1-sol (w6final r1-3, w7z3) is the baseline now, and a gold/hold rerun breaks the token rule | cluster |
| 137 per-kind | ABORT | superseded by 137 cloud61 (551fc8ee) | n/a (doc only) | none | keep (history) | cluster |
| 137 cloud61 assert+ojs | 2/3 | EAEval e834fce9eb report/w6.final.md: Z x3 assert .938 vs .946, ojs .837 vs .822, plan .633, ALL .783 beat=no (CI spans 0); accepted final HITL 9b9b18 | ojs + plan = kept win (on the mean); assert = neutral (gap carried to wave 7, still open) | none of its own; it gated the owner fixes (134 E/F, 132 W6, 131 F, 135 H, 136 W6B) | keep; assert gap belongs to 143 final gate, not a new lever | cluster, EAEval |
| 138 Windows sign-in notify | DONE 3/3 | verified 08b3f872; signin-collector.test 0 failures (re-run today); 30/31 converged at verify (helix unreachable) | kept win (ops) | bin/svc-reconcile.py:945 `fleet.py signin --notify --min-age 3600`; bin/signin-probe.sh | keep | cluster |

## Flags handed to 141 Phase F (cj03)
- None to remove from this share: no prg/ctxcore/bin2md ask-path flag came from 100/106/137/138.
- KEEP EVAL_PREFIX*, EVAL_LAUNCH_JITTER (100; bench rails), PURL_YTDLP* (106; opt-in, default off).
- Lane files corpus.on.bypass / corpus.on.sqlbatch on c00-c08 (from my w7z legs) are 139/140 state: 141 F decides
  them with SQL_BATCH (neutral in w7z3).

## What worked / what cost too much / never again
- Worked: infra fixes first (100) with a hard gate (0 ERR, s429=0, 31/31 ready) -- every later wave's numbers are
  trustworthy because of it; and 137's DEDUP MAP (one owner per overlap, ONE integrate bench) cut a 2nd full bench.
- Cost too much: drift.  A doc-only lserver commit re-pinned by bench-manifest (7176ef70) drifted 30/31 boxes, and in
  wave 7 w7z/w7z2 ran on the old bin2md pin with flags unset -> two benches measured nothing (139/140 untested).
  Also 137's "beat cloud" x3 bar spent a 161x3 to show a CI that still spans 0.
- Never again: launch a bench without checking meta (b2m_sha, flags=1 in the env) BEFORE launch; re-pin the manifest
  for doc-only commits; or set a "beat" bar whose delta is below the x1 noise band (+/-.06 per kind).
