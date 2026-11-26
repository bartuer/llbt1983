# prg pipeline map (plan 158 Phase A, model-free audit)

Source: cluster @ d9483dc2 (prg-ask.sh 2963 lines, prg-raw.sh 140, prg-scope.py 232, prg-mine.sh 185,
prg-silo.sh 412, purl/purl.sh 452) + bin2md cfad6d1. Line numbers are prg-ask.sh unless a file is named.
Default env: PRG_ASK_ONECALL=1 (:298), PRG_ASK_MINE=1 (:232), PRG_ASK_SCOPE=1, PRG_ASK_INTENT=1.

## Stage table (one ask, default env, in execution order)

| # | stage | where | input | output | model calls / ask | rebuilds | fetches | term source |
|---|---|---|---|---|---|---|---|---|
| 1 | fetch (106 T.3) | :147-200 | SOURCE arg: a path, a URL or a recipe name; or the question naming a source | files in the session files dir (purl home); DIR = that dir | 0. `purl intent` is regex recipes (purl.sh:178), not a model | - | purl intent/each: 0..N files | the raw question text (recipe regex) |
| 2 | parse | :220 `prg-silo.sh corpus DIR` -> `bin2md --corpus` | DIR | OUT: *.prg.md, *.prg.jsonl, case.prg.db, schema.prg.json; cached by `.built` and the shared prg-cache (prg-silo.sh:138-149) | 0 | build #1 (a no-op when `.built` is newer than every source) | - | - |
| 3 | mine (157 B.1) | :232-243 -> prg-mine.sh | prose sidecars `*.(docx?\|pdf\|md\|txt\|eml).prg.md` in OUT | DIR/facts/facts.csv (cached by sha in .mine.json) | 1 per 12 KB chunk of every changed prose file (prg-mine.sh:9-10, JOBS 4); 0 when cached | **build #2**: facts.csv changed -> `prg-silo.sh corpus DIR` again (:237) | - | none: it mines every number, not only the asked ones |
| 4 | scope (13 C.2) | :244-256 prg-scope.py pick | wide OUT (> 20 units), the question | scoped OUT/DIR (top K folders) | 0 (BM25) | index once (flock) | - | the question re-tokenised with `TOK=[a-z0-9]+` (prg-scope.py:36): **no CJK** |
| 5 | intent | :290-330 | the question (+ column names) | INTENT.slots {term, task} | **0 by default**: the prg-llm intent call (:304) runs only when ONECALL=0, so default terms = KWTERMS keyword fallback (:312, `scan("[a-z0-9]+")`, length >= 3, stop-words) | - | - | KWTERMS (question words) |
| 6 | token stream | :558-575 prg-raw.sh (rg -F, model-free) | TERMS = slots.term, else KWTERMS | raw rows {arm, file, line, text} | 0 | - | - | slots.term (= KWTERMS under ONECALL) |
| 7 | plan | :729, :964 prg-llm ask_plan (4m tools) | schema + inventory + question | plan tables/SQL + `.terms` + `.cover` | **1** (+1 retry only on a hard error, PRG_ASK_ROUNDS) | - | - | the model's own `.terms` -> merged into INTENT at :1782 (by=model-plan) |
| 8 | cover | :1086 prg-llm ask_cover | plan + inventory | tables to add | 0 under ONECALL (taken from plan `.cover`); 1 when ONECALL=0 | - | - | - |
| 9 | graph partner | :1134 prg-llm ask_partner | candidate-edge tables | tables to add | 0 under ONECALL or an agent plan; 1 when ONECALL=0 | - | - | - |
| 10 | edge terms (e4h) | :1468-1486 prg-raw.sh again | ETERMS = plan `.terms` (+ slots.term when ONECALL=0) | per-file hit counts for join partners | 0 | - | - | plan `.terms` |
| 11 | SQL / cells / assemble | :1500-2890 | plan, case.prg.db | answer.json, commits | 0 (deterministic) | - | - | - |
| 12 | grounding + gap fetch (157 C) | :2893-2935 | intent.json slots.term (keyword + plan terms), facts.csv | answer.json .grounding {rows, sources, fetched, gaps}; gaps -> `purl intent "search the web for ..."` then `exec` re-run ONCE | 0 + the whole re-run (one more plan call, mine on the new files) | build #3: the re-run calls prg-silo corpus again (stage 2) and a re-mine | purl web round: 0..N files | slots.term, substring-matched against facts.csv topic/subject/metric |

Model calls per ask (default, ONECALL=1): **1 plan call + mining** (ceil(changed prose bytes / 12 KB)), and
x2 when the 157 C gap round fires. The baseline before 97 D was 4.2 calls/ask (:297).

## Required items (Phase A.1 checklist)

- **3 term consumers.**
  - (a) prg-raw token stream: KWTERMS or slots.term, :558.
  - (b) prg-scope BM25: its own `[a-z0-9]+` tokenizer, prg-scope.py:36.
  - (c) 157 C grounding + purl gap query: slots.term after the plan merge, :2902.
  - A fourth reader, e4h edge terms (:1468), uses the plan `.terms`.
  - All of them are the question's literal words (or the plan's). There is **0 expansion** anywhere: no alias, unit or
    other-language form.
- **2 purl fetch paths.**
  - 106 T.3 (:147-200): before parse, driven by the question or SOURCE.
  - 157 C (:2893-2935): after SQL, driven by facts.csv gaps.
  - Both call `purl intent | purl each`. Different terms feed them: the raw question vs the gap terms.
- **2 corpus builds.**
  - :220 is the normal build.
  - :237 is the rebuild after mine changed facts.csv.
  - A gap round adds a third, via exec re-run -> :220.
- **prg-llm call sites in prg-ask.sh (4).**
  - :304 intent: dead by default (ONECALL=1).
  - :964 plan: the one call.
  - :1087 cover: dead under ONECALL.
  - :1135 partner: dead under ONECALL.
  - Plus prg-mine.sh:53 (1/chunk).
- **PRG_MINE_MIN.**
  - Code default 1 (:121 help, :2902 `${PRG_MINE_MIN:-1}`).
  - Plan 157 G2 (:58) and C.1 text say 3.
- **eml (106 Y).**
  - prg-mine PROSE includes .eml (prg-mine.sh:61), and the mine gate matches `eml.prg.md` (:233).
  - But bin2md cfad6d1 has no eml reader, so 106 Y is still `[ ]`.
  - Probe: `bin2md t.eml` emits `artifact_type:"text"`, i.e. the raw RFC822 text, headers included.
    A base64/QP body would be mined and searched as encoded bytes.

## Duplicates / incoherences (each with a verdict)

| # | finding | file:line | verdict |
|---|---|---|---|
| D1 | Three term lists for one question: KWTERMS (raw), the TOK regex (scope) and plan `.terms` (e4h, grounding). Each consumer tokenises again, and none of them expands. | prg-ask.sh:312,558,1468,1782,2902; prg-scope.py:36 | verdict: **merge**. Build ONE TERMS list at intent and feed every consumer from it (158 B.1). |
| D2 | The intent prompt that 158 G2 would extend (:304) never runs by default (ONECALL=1, :298). An `alias` slot there would be dead code. | prg-ask.sh:298-309 | verdict: **merge**. Put `alias` in the plan tool schema (the one call, :964), which is what the plan's `.terms` feed already uses. The keyword fallback (CJK 2-grams) is the model-free half. 158 B.1 must target the plan schema, not ask-intent. |
| D3 | CJK question -> KWTERMS = 0 terms, so prg-raw is skipped (:571 needs TERMS > 0). prg-scope TOK also drops CJK. Measured: the jq scan on a CJK question = 0 terms. | prg-ask.sh:312,571; prg-scope.py:36 | verdict: **fix**. Add CJK 2-grams to KWTERMS and to TOK, in the same commit (158 B.1). |
| D4 | The mine gate is "any prose sidecar exists", not "the ask needs prose numbers". Every first ask on a prose folder pays 1 model call per 12 KB, and that happens BEFORE the token search that might already answer it. | prg-ask.sh:232-233 | verdict: **gate**. Search first (prg-raw over prg.md with expanded terms); mine only when the task is numeric and the cells are missing (158 C decides from A/B numbers). |
| D5 | Mining that changed facts.csv triggers a full second corpus build (:237). A gap round triggers mine + rebuild + a second plan call (exec re-run). | prg-ask.sh:236-241, 2931 | verdict: **keep** for now, since the sha cache bounds it. Revisit in 158 C with wall-time numbers: the 157 Z garage run took 244 s, mostly mining. |
| D6 | Grounding is a substring match of the unexpanded terms on facts.csv topic/subject/metric, so a fact worded differently counts as a gap. That fires a web fetch for data the corpus already holds. | prg-ask.sh:2902-2915 | verdict: **merge** into the D1 TERMS list (alias-aware). |
| D7 | PRG_MINE_MIN: the code default is 1, while plan 157 G2/C.1 say 3. | prg-ask.sh:121,2902; 157.prg.facts.mining.org.txt:58,93 | verdict: **fix**. Pick one value in 158 C.2 and change code + 157 text together. |
| D8 | .eml is listed as prose (mine gate, prg-mine PROSE), but bin2md has no MIME reader (106 Y open). Headers and encoded bodies get mined and searched as text. | prg-mine.sh:61; prg-ask.sh:233; bin2md cfad6d1 | verdict: **gate**. Keep .eml in the lists, since plain-text mail works; base64/QP bodies wait on 106 Y. Note this in the 106 Y row; no prg change. |
| D9 | Two purl fetch paths with two term sources: question regex (T.3) vs gap terms (157 C). They share `purl intent \| purl each`. | prg-ask.sh:161-182, 2919-2930 | verdict: **keep** (different triggers). The gap query should use the D1 TERMS. |
| D10 | Dead model branches under the default ONECALL=1: intent :304, cover :1087, partner :1135 (ONECALL=0 = "old"). | prg-ask.sh:298,304,1087,1135 | verdict: **keep** (still the PRG_ASK_ONECALL=0 rollback). List them for a 141 F-style flag cleanup once ONECALL=0 has no user. |

## What this means for 158 B/C
- B.1 should add `alias` to the ONE plan call's terms, not to the dead intent call (D2). TERMS for prg-raw has to be
  known BEFORE the plan, so the pre-plan search uses the keyword + CJK 2-gram terms.
- After the plan, a second prg-raw over the alias terms is model-free and cheap (D1/D6). e4h already does this
  for edges (:1484).
- C decides the mine gate (D4), the rebuild cost (D5) and PRG_MINE_MIN (D7) from the garage A/B numbers.
