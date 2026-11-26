# prg-mine (plan 157): is it a regression risk for ask accuracy or latency?

Plan: (link "../157.prg.facts.mining.org.txt" 0).  Discussed 2026-11-09 by the user and c00_wave.

## Question
Does plan 157 (prg-ask mines numeric facts out of prose, plus one purl round when evidence is thin) regress
ask accuracy or latency?  Should we rerun the rbcb regression?

## Origin
- Requested by the user, not found by intent analysis.  USER VERBATIM in plan 157 (c07_main, 2026-11-09):
  "the mining facts step is general? if so we should plan to add it to the intent step of prg-ask" and
  "if mining in artefacts is not enough, then we need purl to bring in more grounding files as artefacts".
- Precedent: the garage case (chathook plan 07).  Its 16 sources held their numbers only in prose.  ask+ctxcore
  could only derive them once a hand-written facts.csv (74 rows) was in case.prg.db.  157 automates that step.

## Design
- `prg-mine.sh` is standalone, like purl.  It is not part of the ask path.  prg-ask *triggers* it as a pre-step
  (default on, `PRG_ASK_MINE=1`).  The planner then sees `facts` as one more table.  There is no new answer path.

## Risk
- Latency: the first ask on a prose corpus makes one model call per chunk of up to 12 KB (4 parallel), plus an
  optional purl round and one re-run.  The sha cache makes a repeat ask cost 0 mining calls.
  Garage replay: 244 s, with no baseline where mining was off.
- Accuracy: the extra `facts` table (349 rows on garage) may steer the planner, and fetched web files can change
  the answer.  The guard drops every row whose quote is not a verbatim substring of the source.
- Robustness: 2 garage files still fail mining because the model returns an empty reply.  Failures never fail the ask.
- Mismatch: plan G2 says PRG_MINE_MIN = 3, but the code defaults it to 1.

## Conclusion: rbcb is orthogonal, so no rbcb rerun
- Gates, MEASURED: mining runs only when a doc/docx/pdf/md/txt/eml sidecar exists (`prg-ask.sh:232`).  The purl
  round needs `MINED=1` (`prg-ask.sh:2901`).
- rbcb09 inputs, MEASURED: 167 xlsx, 1 pdf, 484 json.  The only prose file is used by one case:
  `S5/pdf-image-grounding_10` (Earnings-Presentation-Q2-2025-FINAL.pdf).
- rbcb is a single-turn, single-Excel suite.  Mining serves multi-file prose corpora.  A clean rbcb run proves
  nothing about 157, and a full rerun mostly measures run-to-run noise (126-130 PASS, see rbcb.gain.ledger.md).

## Open
- 157 has no regression bench.  The right one is a multi-file prose suite (garage + chathook 07 dogfood cases),
  run with PRG_ASK_MINE=0 and then =1, comparing verdict, wall time and calls.  Not planned yet.
