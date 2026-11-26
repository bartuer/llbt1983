### hero5 S5/analyze-data_411 latency (DESKTOP-MTU7IN0, 2026-11-04)

Two onx runs through `bin/bench-ctxcore.sh run --only analyze-data_411` (real Excel, wserver pane, gpt-6.1-sol):

| tag | verdict | calls | wall |
| --- | --- | --- | --- |
| ctxcore-DESKTOP-MTU7IN0-11041935 | PASS (Total Score 1.00) | 11 | 95.8s |
| ctxcore-DESKTOP-MTU7IN0-11041939 | PASS | 10 | 72.1s |

Sources:

- traces: `/workspace/ssg-sim/pair_<tag>_*/r1/onx/traces/*/aserver/*/events.jsonl` (WSL host)
- harness wall: the `*.response.json` durationMs
- prg-ask stage timing: the mtimes of `/tmp/prg-stage/<sid>/stage.*.md` in officeagent-on

### Where the 72.1s goes (rerun)

| kind | s | % |
| --- | --- | --- |
| model think (7 turns) | 37.2 | 52% |
| harness (pre-agent open workbook/pane 17.6, post 5.8) | 23.4 | 32% |
| tool exec (prg-ask 9.4, ctxcore-officejs --apply 1.4) | 10.8 | 15% |
| Excel apply (Office.js) | 0.6 | 1% |

Grading adds about 20s after the wall.

### Findings

1. **A redundant second write path is the main cost.**
2. `ctxcore-officejs --apply` already wrote the answer (t=26s).
3. The model then greps the formula references (turn 4) and hand-writes a 750-token CORREL Office.js program (turn 5, 11.8s). Together that is 17.6s (25%).
4. The first run did it three times (694+437+737 tokens), about +18s, hence 95.8s.
5. **The harness spends 17.6s before the agent starts** (opening the workbook and pane, submitting the prompt).
6. **prg-ask (9.4s) already reuses the corpus cache**, which lives outside the session folder. The rerun logged `E.1 plan-cache: hit` with 0 model calls.
7. Stage split: ingest ~1s, query ~3s, answer->commits ~5s.
8. The full answer memo (prg-ask.sh ~481) is skipped whenever `PRG_STAGE_DIR` is set, and OA always sets it, so it never hits in the pane.

### Fixes (estimated savings)

1. Make `--apply` emit the final formula. Add a ctxcore prose rule: after `--apply`, do not hand-write another Excel program. Saves ~15s (~33s on run 1). **This is the main lever.**
2. Keep the pane and workbook warm between cases. Saves ~8-10s.
3. Allow the answer-cache hit under `PRG_STAGE_DIR`, writing the stage files from the cached bundle. Saves ~8s, but only on a repeated identical ask (bench reruns).

Estimate with all three: ~72s -> ~40s. A faster model only shrinks the 37s think bucket.
