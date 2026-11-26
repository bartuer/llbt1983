# 178 K.1 probe -- 5-class quick classifier on real meeting 51069d46 turns (cj09, 2026-11-23 12:5xZ)

`python3 k1probe.py <segments.jsonl>`: one schema-forced JSON per spoken segment
{class: command|question|bug|demo|unrelated, to_assistant, confidence}, gpt-6.1-sol / ghe, reasoning low, 3 prior segments as context.
It's a separate prototype call and not yet in the worker; K.1 is meant to fold it into the single judge call.

| window | segments | demo | unrelated | question | bug | command | would post (q/cmd/bug & to_assistant) | worker posted |
|---|---|---|---|---|---|---|---|---|
| 11:35-12:05Z (F.30) | 222 | 114 | 59 | 26 | 17 | 6 | 15 | 25 (17 IDK) |
| 12:02-12:54Z | 60 | 29 | 7 | 10 | 4 | 10 | 19 | 14 |

- All 9 chaochao IDK posts of 11:35-12:05 (李刚 data, "What?", ...) -> to_assistant=false -> no post (F.30 fixed in this window).
- Latency per call: p50 2.3 s, p90 3.6 s.
- Misses seen: owner narration that is directive ("然后发到后端去执行", "wi在计划178里面") -> demo (fragments of one command split by ASR; the turner joins them before the judge, so per-turn runs should do better); "跟摄像头没有关系" -> bug (wrong).
- Not done: gold labels (test/fixtures/k1.gold.jsonl) and the in-worker change -- K.1 task 20261123T125204Z-1a363f.
