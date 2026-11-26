# 158 C: prose A/B (PRG_ASK_MINE=0 vs 1) on the garage case

Box c07 (worker c07_67_idle), 2026-11-09, cluster 554ebd9d (158 B terms: alias + CJK 2-grams), one fresh copy of
/workspace/upload/garage_of_real_estate_research per run (no facts/, no data/), PRG_CACHE=0, PRG_ASK_ANSWER_CACHE=0.
prg-llm calls counted with PRG_LLM_CALLS_LOG. Script: /tmp/158c/run.sh (4 asks, run serially).

| run | question | MINE | rc | wall s | prg-llm calls | groups / rows / sources | R1a 0.8-1.0 / R1b 1.0-1.2 cited (token-stream files) | grounding |
|---|---|---|---|---|---|---|---|---|
| q1.mine0 | 157 Z: 按户型面积段给出新建住宅车位配比建议区间，并给出依据 | 0 | 0 | **24** | **1** | 2 / 38 / 2 (xlsx 建议推导 holds R1a+R1b) | 3 / 3 files | n/a |
| q1.mine1 | same | 1 | 0 | 242 | 38 (32 ok, 4 empty, 2 HTTP 429) | 4 / 26 / 3 (no facts table picked) | 3 / 3 files | rows 124, 9 src, 17 gaps -> web round fetched 0 (curl 403) |
| q2.mine0 | find: 哪些文件提到了地下车库车位去化的难点？ | 0 | 0 | **27** | **1** | 3 / 120 / 3 | n/a (find) | n/a |
| q2.mine1 | same | 1 | 0 | 182 | 36 (31 ok, 5 empty) | 4 / 284 / 4 (1 = facts) | n/a | rows 97, 9 src, 22 gaps -> web 0 |

Reading:
- Mining cost 10x wall time and 36-38x model calls. For the numeric question it added NO cited value: R1a/R1b are already
  in the xlsx sheet 建议推导 and in 3 prose files, which token search (with 158 B terms) finds.
- For the find question the facts rows only add noise, since "which files mention X" is a token-search task.
- The grounding gaps are mostly CJK 2-gram fragments (出依, 段给, 了地 ...). Substring-matched against facts.csv, they always
  "gap", so with mining on every CJK ask also fires a web round. Here that round fetched 0 (403s).
- 157 Z's 244 s / 349 facts lines on the same case matches q1.mine1, so this is not a fluke.

## Verdict (158 C.2)
- Mining gate: **off by default**. `PRG_ASK_MINE=1` opts in. prg-ask.sh:232 is now `${PRG_ASK_MINE:-0} = 1`, and prg-mine.test.sh
  exports PRG_ASK_MINE=1. Search first, mine second: prg-mine stays an explicit tool, e.g. for a whole-folder facts
  table built once, offline.
- The "numeric task only" gate was rejected: q1 is the numeric case, and it still got nothing from mining. The plan call
  labelled q1 `find` anyway, so a task gate would not have fired reliably.
- PRG_MINE_MIN: **1** (the code value, kept). Plan 157 G2 text changed from 3 to "1; 158 C.2". 157 C grounding only runs when
  mining ran, so with mining off it is opt-in too. A higher MIN would fire even more web rounds on CJK fragment gaps.
- Follow-up (not done here): when mining is on, grounding gaps should ignore the 2-gram terms (158 B adds them to
  slots.term). A follow-up item belongs to the orch.

:test_tool: `bash .github/skills/prg/test/prg-mine.test.sh && bash .github/skills/prg/test/prg-mine.test.sh gap`
-> prg-mine: 20 pass, 0 fail; prg-mine gap: 13 pass, 0 fail.
