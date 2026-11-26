# Context engine: search + grounding over any folder of binary files

One super tool for Omni / cross-app agents: **purl** fetches, **bin2md** turns any document into two streams, **prg**
searches and joins them with SQL + jq + rg, **ctxcore** writes the grounded answer into Excel.  No model on the data
path: the model only states the question; every number it returns carries its file, sheet and cell address.

## 1. The whole structure

```mermaid
flowchart LR
  W[sources] -->|purl| F[(folder)]
  F -->|bin2md| T[token stream .prg.md]
  F -->|bin2md| C[cell stream .prg.jsonl]
  C -->|bin2md: types, joins| S[schema + joins]
  C -->|bin2md --cells-db| D[(SQLite case.prg.db)]
  Q[question] --> P{prg ask}
  T -->|rg| P
  S -->|fk| P
  D -->|SQL cells| P
  P --> A[answer.json]
  A -->|ctxcore| X[Excel]
```

| piece | input language | runtime | output |
|---|---|---|---|
| purl | a recipe (JSON: endpoint, query, jq paths) | curl + jq | files in a folder |
| bin2md | 10 document kinds (pdf docx pptx xlsx doc xls ppt rtf odt text; zip as container) | C, one process | token stream + cell stream + SQLite |
| prg | SOURCE / TERM / TASK slots of the utterance | GNU parallel + rg + jq + SQLite | answer.json with addressed cells |
| ctxcore | answer.json / commits | Office.js generator (JS) | one-line scripts, chunked, verified by readback |

Each is a small, efficient language runtime: a fixed input grammar, a deterministic evaluator, a machine-readable
contract (`bin2md --help` is its own JSON schema).  Correctness is gated by oracles, not by review: bin2md native
SQL == the jq oracle on 3,602,459 addressed cells (0 diff).

## 2. bin2md: the two streams

```mermaid
flowchart TB
  F[any document] --> Z[sniff + unzip + parse]
  Z --> B[blocks: headings, paragraphs, lists, tables as text]
  Z --> G[grid: every table cell with r, c, type, A1 address]
  B --> TS["TOKEN STREAM  name.prg.md  -- for rg / reading"]
  G --> CS["CELL STREAM  name.prg.jsonl  -- k=cell rows"]
  CS --> TI[1 semantic type inference: declared type, strict number grammar, header row]
  TI --> JC[2 semantic join: value overlap, never header names]
  JC --> SCH[3 semantic schema: schema.prg.json, fk]
  SCH -->|bin2md| DB[(case.prg.db: SQLite)]
  DB --> DSC[4 discovery: catalog, --query-loop, MCP]
```

| | token stream | cell stream |
|---|---|---|
| file | `<src>.prg.md` | `<src>.prg.jsonl` |
| unit | markdown block (text, heading, table as text) | one row per cell: `{k:"cell", tbl, r, c, v, t, a, s}` |
| used by | `rg -l TERM *.prg.md`: which document / slide / memo mentions a term | SQL over `case.prg.db`; jq oracles |
| question it answers | "where is it said?" | "what is the value, and at which address?" |
| scale (measured) | 1 per document | cells outnumber blocks 8x (40 xlsx: 40,412 vs 4,774) |

**From cell stream to SQLite: bin2md's main job is four semantic steps** (owner 11-24T01:18Z):

| step | what bin2md does | file |
|---|---|---|
| semantic type inference | type = what the SOURCE declared (xlsx `t=`), never re-guessed ("0417" stays text); undeclared cells (csv, pdf, docx) pass a strict number grammar; header = first full-width row; transposed tables detected | `emit.c`, `catalog.c` |
| semantic join | column pairs scored by MEASURED value overlap, never header names (0 shared = reject even if names match); generate loose, decide strict; == the jq reference, 0 diff | `joincand.c`, `joingraph.c` |
| semantic schema | `schema.prg.json`: tables, columns, types, fk; ids are live jq paths; rebuilt from the published `join.prg.jsonl`, so doc and data cannot disagree | `schemadoc.c` |
| discovery | catalog rows make EVERY table visible, even with no join (19% of columns were unlistable before); `--query-loop` and an MCP server let an agent discover the schema and query it | `catalog.c`, `mcp.c` |

The fk links let one SQL question join facts from different files (a city table in a PDF with a project table in a
Word file).  The three demo cases: Garage 28 tables / 36 joins, Scout 1960 / 1793, SVB 324 / 1.

## 3. Why it is fast and trustworthy

- **Model-free data path.** Build: 12 mixed documents -> 27 tables in 0.09 s; a query ~8-11 ms on a warm db.
- **Addresses, not prose.** A cell from an xlsx table carries `"a":"C5"`; ctxcore writes there; readback verifies.
- **Stdlib engines.** SQLite for joins, jq for shape, rg for text, GNU parallel for fan-out: no service to run.
- **Same shape for every format.** A query written for a workbook also runs on a Word table or a slide table.

Sources: prg skill (`~/.copilot/skills/prg/SKILL.md`: bin2md section, SQL leg, oracle gate), bin2md
(`src/joincand.c`, `src/joingraph.c`, `bin2md --help`), OfficeAgent `fix.archive/ctxcore-source-map.md`,
purl skill.  Counts MEASURED 2026-11-24 on c01 / c07 / c04.
