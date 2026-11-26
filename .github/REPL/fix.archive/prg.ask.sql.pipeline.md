# prg ask — how a question becomes SQL (6 steps)

- **Date:** 2026-10-18
- **Target:** `.github/skills/prg/prg-ask.sh` @ 4f100f03 (1987 lines)
- **Related:**
  - `81.prg-ask.sql-audit.md` (size, WHERE and recall)
  - `prg-ask.sql-skill-gap.md` (the numbers-stored-as-text gap)

**Core rule: the model never writes SQL; it writes a PLAN.**
- Every statement is assembled by jq inside `prg-ask.sh`, with no model call.
- The model's `where` and `agg` strings are the only SQL text it supplies.
- They are pasted into those statements verbatim.

## 1. Plan (the only model-touched step)

The plan comes from `PRG_ASK_PLAN` (written by an agent) or from the planner prompt (`prg-ask.sh:582-592`; model = `PRG_ASK_MODEL`).

The planner prompt is given:
- the question;
- `schema.prg.sql` (one comment banner and CREATE TABLE per table);
- a size map (file [sheet], rows, cols and bytes per row);
- the byte budget (`PRG_ASK_BUDGET`, default 80000);
- the intent's TASK and TERMS.

Its output is checked against `schema/ask-plan.schema.json`:

```json
{"terms":[...], "tables":[{"table":"<sqlname>", "where":"<SQLite over alias t>",
  "cols":["c1","c2"], "agg":"COUNT(*) AS n, MIN(t.\"ts\") AS first_ts"}]}
```

The prompt's only SQL rules:
- `CAST(t."col" AS TEXT)` for numbers;
- `LIKE`/`TRIM`/`UPPER` for names;
- the `<col>__dt` ISO column for dates;
- put every defining condition in `where` (never only inside a CASE in `agg`).

A plan cache (E.1) reuses the plan for a repeated question with 0 model calls.

## 2. Check each picked table (~446-626)

- **Size it:** `SELECT count(*), sum(len) FROM "tbl" t WHERE <where>`.
- **A WHERE that errors or matches 0 rows** is repaired or dropped. A 0-row table is read whole (`+zero`).
- **A small table** (rows ≤ `PRG_ASK_PLAN_MINROWS`, 1000) is read whole and its WHERE is ignored (75/R3 guard: such filters cut gold rows). `keepw` is the exception: it keeps the WHERE.
- **`agg` is test-run** as `SELECT MIN(t.rowid) AS _row, <agg> FROM "tbl" t WHERE …`. An error goes to `qerr` and triggers the retry round.

## 3. Widen: add related tables without a model (~931-1110, JOIN 1198-1713)

| Stage | Adds | Switch |
|---|---|---|
| graph partner (K6.2) | a table in another file that shares a picked table's key (`LINKS`) | `PRG_ASK_K62` |
| sibling (Y1e) | the other tabs of the same workbook or file | — |
| terms (E4h) | the join partner of a file that rg hit on the terms | `PRG_ASK_TERMS=1` |
| closure | tables reached through a link chain | — |
| JOIN | a join SQL with `_row_a`/`_row_b` (`sql[].join_tbl`) | `PRG_ASK_NO_JOIN=1` turns it off |

Keys are never converted. Both sides are `CAST(t."k" AS TEXT)`, in the IN-subquery form or the JOIN form.

## 4. Choose wide or precise (81/C.9, ~1225-1264)

- **Wide (default).** For every table, including the widened ones, `cols` is removed and `agg` is kept as `wagg` (one extra statement):
  `SELECT t.rowid AS _row, t.* FROM "tbl" t [WHERE w]`.
- **Precise fallback.** Used only when the wide estimate exceeds `PRG_ASK_WIDE_BUDGET` (default unbounded). It:
  - applies `cols` and `agg`;
  - drops the added-stage tables, the JOIN and the term-token grep.
- `meta.precise` = `wide | fallback`.
- `PRG_ASK_EXPAND=1` always uses wide; `PRG_ASK_PRECISE_FIRST=1` restores the old always-precise rule.

## 5. Build the final SQL (~1327)

There are three statement shapes:

```sql
-- raw pick
SELECT t.rowid AS _row, <t.* | t."c1", ...> FROM "tbl" t [WHERE w]
-- agg pick: the first evidence row is cited
SELECT MIN(t.rowid) AS _row, <agg> FROM "tbl" t [WHERE w]
-- agg cite: the evidence rows, at most PRG_ASK_CITE_MAX (20), reported as truncated:true + rows_total
SELECT t.rowid AS _row, <cols> FROM "tbl" t [WHERE w] ...
```

- **`t.rowid AS _row` is mandatory.** A statement without it is rejected, never run.
  - It is what makes `bin2md` return the xlsx cell address `a`.
  - "An address is read, never computed."
- **A projection always keeps** `_row`, the WHERE columns and the first text column. Unknown `cols` names are dropped; if none are left, it falls back to `t.*`.
- **Bigtable (95 B.1):** a sheet over `PRG_BIGTABLE_CELLS` becomes a column map instead of a full pull.
  - It contains the agg (or `wagg`) plus a cite that names every column.
  - The cite has min(`PRG_ASK_BIGTABLE_CITE`=10, 200/cols) rows, and at least 2.
- **Size check:** `check()` (`jq/ask-check.jq`) estimates the bytes before the cells are built, to within 10%.

## 6. Run and assemble

- `bin2md --query-loop case.prg.db` runs every statement. The r=1 header row names `src`/`col`, and file/sheet come from `schema.prg.json`.
- `prg-raw.sh` runs the token stream (rg over `*.prg.md` plus files with no sidecar) in the background.
- `prg-cite.sh` maps a generated column (`x__num`, `__dt`, `__sec`) back to its source column for citation.
- One `jq -n` writes `answer.json` (`schema/answer.schema.json`) plus the replay bundle: the SQL files (`NN.sql`), `raw.rg`, `raw.jq` and `raw.parallel`.
- Exit codes: 0 ok, 2 usage/deps/drift, 4 DIR absent, 5 corpus/query failed, 6 strict schema violation.

## Known gap -> landed (plan 107)

- Was: step 1's `where`/`agg` went to SQLite verbatim, so a model-written `CAST(x AS REAL)`, `SUM(x)` or `MAX(x)` on a number stored as text ('1,234') was silently wrong, and `__num` was used only at step 6, for citation.
- Landed:
  - prompt rule read at run time from `sql/SKILL.md` `<!-- prg-ask:rules -->`, so the two cannot drift (107 B.1, 1d025539);
  - `jq/num-rewrite.jq` rewrites every numeric site in `where`/`agg`/`wagg` to `t."X__num"` or the GUIDE §1 recipe, then logs `prg-ask num-twin: tbl.X -> X__num|recipe` and writes `meta.num_rewrite` (107 B.2/B.3, 1d025539). The interim `__num` guards were dropped once bin2md 11 C was pinned (107 Z.3, 5ad84da4);
  - `jq/num-probe.jq` runs the G4 three-way probe on each agg cell. A disagreement goes to `meta.num_disagree` (107 E.3, bac100b5);
  - the schema cut is never silent: `schema-cut.awk` cuts only on CREATE TABLE boundaries and reports `meta.schema_cut` (107 D, bd73b49d);
  - `--lint-sql` flags NUMTEXT/NUMTWIN/GLOB09/KEYCAST/DATETXT (107 A, 98e20365).
- Proof: `test/ask-sql-rules.test.sh`. On the old path the `m` sheet gives SUM 3002 and MAX 'n/a'; on the new path it gives 4268.56 and 2500 (107 E, bac100b5). Frozen-plan replay of gold250/hold250 shows 0 flips and 0.0pp (107 F, c23ba216).

## Evidence

- Header pipeline (intent → corpus → tokens → SQL → cells → jq). [`.github/skills/prg/prg-ask.sh:1-22`]
- Planner prompt and agg instructions. [`.github/skills/prg/prg-ask.sh:582-592`]
- Count probe per pick. [`.github/skills/prg/prg-ask.sh:456`]
- agg test-run with `MIN(t.rowid) AS _row`. [`.github/skills/prg/prg-ask.sh:624`]
- Keys as TEXT in JOIN/IN. [`.github/skills/prg/prg-ask.sh:1198`] [`:1288`] [`:1428`] [`:1713`]
- Wide-first and precise fallback. [`.github/skills/prg/prg-ask.sh:1225-1264`]
- Final pick assembly (small-table WHERE drop, cols kept, agg cite cap). [`.github/skills/prg/prg-ask.sh:1327-1345`]
- `__num`/`__dt`/`__sec` mapped to the source column. [`.github/skills/prg/prg-cite.sh:50`]
