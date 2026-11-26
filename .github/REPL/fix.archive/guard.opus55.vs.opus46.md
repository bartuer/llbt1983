# Guard set: claude-opus-5-5 vs claude-opus-4-6 (lserver arm, 2026-10-04)

Same set (sets/guard.jsonl, 300 qs / 265 cases), same box (cj10 host), same code:
prg_sha 590be48, grade_sha 4d14f5b, -P 6 each, run side by side 07:16-08:08Z (~52 min, 0 x 429 retries).

| iter          | model           | PASS | %     |
|---------------|-----------------|------|-------|
| hc.guard.o55  | claude-opus-5-5 | 101  | 33.7% |
| hc.guard.o46  | claude-opus-4-6 | 106  | 35.3% |
| hc.guard.r3b  | claude-opus-4-6 (prg 88b477a, grade 8a25c84) | 110 | 36.7% |
| keyword base  | none            | 52   | 17.3% |

Paired o55 vs o46: both 91, o55-only 10, o46-only 15, union 116 (38.7%).
Sign test on 25 discordant -> no significant difference.  o46 vs r3b: +3/-7 (code/grade drift + model noise).

Per qclass (n, o55, o46): negative 70 13 17 · multi-file 67 14 15 · agg 55 25 26 ·
join 47 22 22 · norm-join 43 18 17 · xtype 18 9 9.

## Conclusion
The ~2x over keyword comes from the model-plan STAGE, not the model tier: a stronger
reasoner does not move the guard score.  The ceiling is elsewhere (retrieval/grading,
negative + multi-file classes ~20%).  Union 116 says ~10 qs are model-noise flips.

## Trap found on the way (fixed @590be48)
lserver 400s claude-opus-5-5 on ANY forced tool_choice ("type tool and any are not
supported for this model").  prg-llm.sh then exited 3 and prg-ask silently fell back to
keyword (first o55 attempt: 0/29 intent.by=model-plan).  prg-llm now resends once with
tool_choice=auto (one tool attached -> the model still calls it).
Check `jq .by */*/run.*/ask/intent.json` is model-plan before trusting a model-arm run.
Also: the officeagent-dev container cannot run prg-ask (older jq: compile error) -- run on
the host with PRG_LLM_URL=http://localhost:11434.
