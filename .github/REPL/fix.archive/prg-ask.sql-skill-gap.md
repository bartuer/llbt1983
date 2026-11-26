# prg-ask.sh does not use the sql skill's learnings (issue)

- **Date:** 2026-10-18
- **Target:** `.github/skills/prg/prg-ask.sh` @ 4f100f03 (1987 lines)
- **Rules source:**
  - `.github/skills/sql/SKILL.md` (90 lines)
  - `.github/skills/sql/GUIDE.md` (541 lines)
- **Related:** `81.prg-ask.sql-audit.md`. That audit covered the size, WHERE and recall of the SQL; this issue is about whether the SQL it runs is correct.

## Question

When `prg ask` generates SQL, does it use the learnings and findings in `sql/SKILL.md`?

## Answer: no, it does not read them; a few rules were copied in by hand

`rg -n 'skills/sql|sql/SKILL|GUIDE' .github/skills/prg/*.sh` returns 0 hits. The planner prompt (`prg-ask.sh:582-592`) is its own text.

| sql/SKILL.md rule | In prg-ask? | Where |
|---|---|---|
| Never convert join keys; keys stay TEXT | yes (copied) | JOIN/IN builders cast both sides `AS TEXT`: `prg-ask.sh:1198, 1288, 1428, 1713` |
| Dates: compare on the ISO `<col>__dt` twin | yes (copied) | planner prompt, about line 587 |
| Names: `LIKE`/`TRIM`/`UPPER` | yes (copied) | planner prompt |
| Read the schema first; do not prune it (GUIDE §2) | yes, but only as advice | `prg/SKILL.md` step 1 tells the agent to `cat schema.prg.sql`; nothing enforces it |
| **CAST of TEXT is silently wrong; SUM/AVG/MAX coerce the same way (GUIDE §1)** | **NO** | see below |
| No `GLOB '[0-9]*'` guard | no (not mentioned) | — |
| Verify with a three-way probe (GUIDE §6) | **NO** | the only check comes later, in askbench `grade-l2.sh` |
| Write-back goes through `prg-addr.sh` | n/a | prg-ask already emits addressed cells |

## The gap that matters: numbers stored as text in `agg` and `where`

The planner invites the model to write numeric SQL, and nothing steers it to the repaired column:
- `agg` = `COUNT(*)`, `SUM(..)`, `MIN/MAX(..)` (prompt line 592);
- `where` with `CAST(t.x AS REAL)<=0`.

bin2md already emits the fix. `insert.prg.sql` carries a generated `<col>__num` beside every column whose values needed repair, and `schema.prg.sql` still lists it by name.

But `__num` is never mentioned in `prg-ask.sh`. Its only prg consumer is `prg-cite.sh:50`, which maps the twin back to its source column for citation.

The skill teaches the trap itself. `prg/SKILL.md:65` (the S3-7371 example) uses `CAST(t.p_avg_mw AS REAL)<=0`.

Reproduction (sqlite3 3.45, run on 2026-10-18):

```
CREATE TABLE t(x TEXT); INSERT INTO t VALUES('1,234'),('500');
SELECT SUM(CAST(x AS REAL)), MAX(x), SUM(x) FROM t;
-> 501.0 | 500 | 501.0        -- truth: 1734 | 1234 | 1734
```

All three aggregates are wrong, and rc is 0. On a NUM column that holds one `'1,234.50'` cell, `max()` returns the text value, because text sorts above every number (bin2md `--help`, the `--emit-ddl` note).

## Impact

- Lookup, join and date answers already follow the learnings.
- Count/total/max answers on a column that holds thousands separators, currency, `%`, or a formula string can be silently wrong.
- The answer still cites the right rows, so the evidence looks fine while the agg cell is wrong.

## Proposed fixes (for the plan) -- all landed, plan 107

1. [X] **Prompt (one line).** -- landed 107 B.1 1d025539 (block sourced from `sql/SKILL.md` `<!-- prg-ask:rules -->`).
   - Add: "for a numeric compare or aggregate, use `t."<col>__num"` when the schema lists it; never `CAST(text AS REAL/INTEGER)`; never a `GLOB '[0-9]*'` guard".
   - Ideally source the line from `sql/SKILL.md` rather than restating it, so the two cannot drift.
2. [X] **Builder rewrite (deterministic, no model).** -- landed 107 B.2/B.3 1d025539 (`jq/num-rewrite.jq`, + GUIDE §1 recipe when no twin, `meta.num_rewrite`); interim guards dropped 107 Z.3 5ad84da4.
   - Before running a plan's `where`/`agg`, rewrite `CAST(t."X" AS REAL|INTEGER|NUMERIC)` and a bare `SUM/AVG/MIN/MAX(t."X")` to `t."X__num"` when `X__num` exists in that table's schema.
   - Log `prg-ask num-twin: X -> X__num` on stderr.
3. [X] **Doc.** -- landed 107 B.5 1d025539.  Fix the `prg/SKILL.md:65` example to the `__num` form, or note that `p_avg_mw` is clean.
4. [X] **Gate.** -- landed 107 E bac100b5 (`test/ask-sql-rules.test.sh` + `fixtures/sql107.mk.py`: old 3002 / new 4268.56 on the `m` sheet; the 14 GUIDE §1 inputs on `amt`).
   - Build a case folder with a csv/xlsx column that holds `'1,234'`, `'500'` and `'12%'`.
   - Run `PRG_ASK_PLAN` with `agg: SUM(CAST(t.x AS REAL))`.
   - The old path must yield 501, which proves the test catches the bug. The new path must yield 1734.
   - The naive arm is plain `sqlite3` over `insert.prg.sql`.
5. [X] **Optional: GUIDE §6 three-way probe as a self-check on agg cells.** -- landed 107 E.3 bac100b5 (`jq/num-probe.jq`, `meta.num_disagree`).
   - Compute each agg cell three ways: raw, `__num`, and a jq sum over the sidecar.
   - Flag a disagreement in `answer.json` `meta` as `num_disagree`, rather than silently picking one.
6. [X] **Measure first.** -- 107 A 98e20365 (0 of the gold250 numeric sites hit a twin: a correctness guard, not a recall lever); 107 F c23ba216 (frozen replay gold250/hold250 0 flips, 0.0pp).
   - Count how many askbench gold questions touch a column that has an `__num` twin, and how many of their agg cells change under fix 2.
   - That count tells whether this is a recall lever or only a correctness guard.

## Evidence

- No prg script references the sql skill. [`rg 'skills/sql|sql/SKILL' .github/skills/prg/*.sh` → 0]
- Join keys are TEXT. [`.github/skills/prg/prg-ask.sh:1198`] [`:1288`] [`:1428`] [`:1713`]
- The planner prompt invites `agg` with SUM/COUNT/MAX. [`.github/skills/prg/prg-ask.sh:592`]
- `__num` is consumed only for citation. [`.github/skills/prg/prg-cite.sh:50`]
- The skill example uses CAST AS REAL. [`.github/skills/prg/SKILL.md:65`]
- The CAST/SUM/MAX trap reproduced: 501 vs 1734. [sqlite3 :memory:, 2026-10-18]
