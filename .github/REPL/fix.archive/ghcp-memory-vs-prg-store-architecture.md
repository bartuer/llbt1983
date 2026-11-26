# GHCP CLI memory vs the prg store: what to keep where

Date 2026-10-25. Plan 120 (keep.prg.cache), Context "memory" block and Phase D.
Sources: docs.github.com/copilot/concepts/agents/copilot-memory, CLI `/help`
(`/memory`), and the 120.Z onx multi-turn runs (askbench-eval h30.debug/120.Z).

## 1. The two kinds of memory we have

| | GHCP Copilot Memory | prg store (`~/.copilot/prg-cache/<name>-<cksum>/`) |
|---|---|---|
| Content | short natural-language facts | case.prg.db, join/schema, plan-cache, answer memo, (D) asks.jsonl |
| Writer | the model, through a tool call | scripts (prg-silo.sh, prg-ask.sh) |
| Reader | the model, in its context | scripts plus the model (via the prompt prg-ask builds) |
| Key | the model's own judgment | DIR cksum, source mtimes (`.built`), question/schema hash |
| Freshness | repo facts checked against git code; deleted after 28 days unused | rebuilt when a source changes (build-aside) |
| Scope | user-level (preferences) or repo-level (needs a GitHub repo with write access) | per folder, shared by every session on the box |
| Script API | none | plain files |
| Where it works | CLI, cloud agent, code review, autofix (if enabled) | anywhere prg runs: CLI, onx add-in container, bench |

## 2. Rule: memory is a pointer layer for the agent, the store holds the data

- **Data and computed results go in the store.** Rows, SQL, raw-search hits and
  plans are bytes that must be exact and must go invalid when the source changes.
  Memory has no source-change check (the asked folder is not a git repo), and
  prg-ask (bash plus prg-llm.sh) cannot read or write it.
- **The address of the store is computed, not remembered.** `prg-silo.sh` derives
  OUT from the folder path. A memory fact saying "the cache is at X" adds nothing
  and can go stale after a move or purge.
- **"What we did last turn" goes in the store too** (plan 120 Phase D:
  `<store>/asks.jsonl`). It is tied to one build and read by the script, so every
  agent (CLI, add-in, bench) gets the same reuse with no model cooperation.

## 3. What memory IS good for here (no code needed)

1. **User preferences across conversations.** "Answer in $", "one-page
   summary", "always show the SQL", "my data lives under /workspace/dataset".
   These are user-level facts. They are exactly the feature's design and save
   a clarifying turn.
2. **Repo conventions for the dev sessions that build bin2md/cluster** (repo
   facts with code citations, validated against the branch). Examples: "run
   `make test` before pushing bin2md", "prg tests live in
   .github/skills/prg/test/". These overlap with copilot-instructions.md.
   **Rule: if it must hold for every session, put it in the versioned
   instruction file. Memory is only for what the model learns ad hoc.**
3. **Steering the outer agent to the skill.** If a measured turn shows the
   agent ignoring prg and re-reading a workbook cell by cell, the fix is a
   versioned SKILL.md line first. A memory fact is a fallback, not the
   mechanism.

## 4. What memory is NOT good for (rejected, plan 120 Context)

- The index, db or any cache payload: binary, large, needs exact bytes.
- Answer or plan memo ("C7 total = 829850.99"): goes stale silently when the
  workbook changes, and has no freshness check.
- clean-spec hints: clean.prg.json already persists them per DIR, and the
  prompt is built by clean-spec-prompt.py, not by the GHCP agent.
- Anything the bench must reproduce: memory is per-user, model-chosen and not
  deterministic, so runs would not be comparable.

## 5. Measured motivation (120.Z, onx, wide100k, turns 2-3)

- The db already survives the turn: corpus step 0.06 s (turn 1: 6.7 s),
  reused 8/8.
- Each later turn still re-does work: prg-raw search 20 s (hits the timeout),
  SQL 16-19 s, ~45 s in 8 model calls. Plan and answer caches got 0 hits
  because every turn asks a new question.
- 0 `store_memory` calls in the 12 onx turns: the add-in agent does not use
  memory today, so a design that depends on it would not run there at all.

So the cross-turn gain is in the store, not in memory: plan 128 (128.memory.killer.scenario.org.txt) logs each ask with its sid in `<store>/asks.jsonl`, and the next turn reads those lines plus a digest of their events.jsonl.

## 6. Revisit when

- GHCP exposes a script or MCP API for memory with a caller-supplied key and
  invalidation. Then a store pointer and the ask log summary could be mirrored
  there for agents that cannot see the filesystem (for example a cloud agent
  without the box).
- The onx container enables memory and a measured session shows the agent
  re-asking preferences every turn. Then rely on user-level facts there.
