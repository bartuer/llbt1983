# 5. Nobody looked for the gold answer. It is in the folder.

**Problem.** The bench PASS means "the Office.js is valid and runs in the mock".
We assumed the corpus has no ground truth because `target_file` is null and
summary.md has no "expected" field. That was wrong. We didn't look.

## Where the answer is

The interviewer agent built each case's files with traps on purpose, and
**wrote them down** in `transcript.json`. 20699_v2, verbatim (trimmed):

> Traps captured verbally for my notes: (1) Boise revenue $387,915 vs
> $402,115 — $14.2K disputed credit memos, timing/policy difference;
> (2) corporate allocation $34.2K pushed to branches so every op income figure
> disagrees — pure definition; (3) p.15 "Distribution Cost" ... also pulls ~$27K
> driver OT out of GL 6000, stated only in a slide footnote ...; (4) Portland plan
> $925K on the slide vs stale $885K in the user's Budget FY25 tab.

That is a full answer key: expected values, both sources, the
classification (error vs definition), and the hidden join.

| signal (grep over 1224 transcripts) | cases |
|---|---|
| mentions trap / planted / deliberate | 1224 |
| "the trap(s)" | 1056 |
| enumerated list `(1) ... (2)` | 337 |
| enumerated traps in a parseable form | 402 |
| "traps captured" | 160 |
| discrepancy / mismatch / doesn't tie | 737 |

Also: `tool_calls[].arguments.code` holds the **python that generated every
file** (`execute_python`; grid wave has full results). The real values can be
re-derived from it, so cell-level gold is possible without hand labels.

## Fix — gold extraction (one model-free pass + one LLM pass)

1. Model-free: for each case pull the trap paragraph(s) from interviewer turns
   + generator code → `gold/<id>.json` = `[{claim, values[], sources[], kind}]`.
2. LLM pass (once, cached, in git): normalize each claim to
   `{value_a, file_a, value_b, file_b, kind: error|definition|stale|trap-file}`.
3. Bench grading: recall of gold traps found in the answer JSON (value match
   after type and unit normalization) + 0 cells from `unrelated` files. Then
   PASS means the answer is correct, not only that the code runs.
4. Start with the 160 "traps captured" cases (cleanest), stratified per
   `1-distribution.md`.
