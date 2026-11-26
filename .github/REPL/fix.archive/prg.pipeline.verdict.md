# 158 Z: prg pipeline audit -- verdict (search first, mine second)

Box c08 (c08_67_idle), 2026-11-09, cluster @ 54dfc1ce.  Goal G1-G3 checked against
(link "prg.pipeline.map.md") and the C.1 numbers in (link "prg-mine.prose.ab.md").

| goal | evidence | status vs map |
|---|---|---|
| G1 map | prg.pipeline.map.md @ 4ae9b311: stage table + D1-D10 with file:line + verdict | met |
| G2 alias + CJK 2-grams | 554ebd9d: slots.term = term + alias (prg-ask.sh:332-334), plan alias merged (:1473 ETERMS, :1787), CJK 2-grams in KWTERMS + prg-scope toks; ask-intent I5 (alias -> prg-raw hit) / I6 (NO_MODEL 2-gram hit), 0 extra model calls | D1 merge, D2 merge (plan schema carries alias), D3 fix, D6 merge (grounding reads slots.term) -- all done |
| G3 prose A/B | 54dfc1ce: q1 mine0 24 s / 1 call vs mine1 242 s / 38 calls, same R1a/R1b cited (3/3 files); q2 find mine0 27 s / 1 call vs mine1 182 s / 36 calls | D4 gate -> **mining off by default** (`PRG_ASK_MINE=1` opts in, prg-ask.sh:232); D5 keep (moot when off); D7 fix -> PRG_MINE_MIN=1 in code + 157 G2 |

Untouched by 158 (verdict keep): D8 (.eml waits on 106 Y), D9 (two purl paths; gap query reads slots.term), D10 (ONECALL=0
rollback branches).

Open follow-ups (for the orch, not 158 scope):
- With `PRG_ASK_MINE=1`, 157 C grounding counts CJK 2-gram fragments (出依, 段给 ...) as gaps -> spurious web rounds.
  Grounding should skip 2-gram-only terms.
- Map note "after the plan, a second prg-raw over the alias terms": alias reaches e4h/ETERMS and labels; the pre-plan
  prg-raw still runs on keyword + 2-gram terms only.
