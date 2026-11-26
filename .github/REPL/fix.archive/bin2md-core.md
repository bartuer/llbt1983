# bin2md — the system core, explained (plan 70 Phase B)

Measured 2026-10-03 on host c10:
- binary: `/usr/local/bin/bin2md` (sha256 2cdc42ff, `--help .version` = `bin2md/2`)
- source: `/workspace/bin2md` @ 3bc8e87

Every `file:line` anchor below points into that source tree.

Every line that starts with `$ ` is a repro. Each one is one line, asserts
the claim next to it, and runs on the plan-70 probe case
`soc-11-1011.00_task-8825_v2` (4 xlsx, 3 pptx, 1 csv). The repros run on a
scratch copy and never touch the dataset. To run them all in order (shell
variables carry over from line to line):

    rg '^\s*\$ ' bin2md-core.md | sed 's/^\s*\$ //' | bash -e

## 0. Set up a scratch copy of the probe case

Copy the source documents only, never the committed artifacts:

$ P=/workspace/datasets/microcosmo/crossapp-cases-1224/cases/soc-11-1011.00_task-8825_v2/files; W=$(mktemp -d /tmp/b2mcore.XXXX); cp "$P"/*.xlsx "$P"/*.pptx "$P"/*.csv "$W"/; test "$(ls "$W" | wc -l)" -eq 8
$ S=/workspace/bin2md/src; DB="$W/case.prg.db"; command -v bin2md >/dev/null && command -v jq >/dev/null && command -v sqlite3 >/dev/null

## 1. Bytes → the 7 artifacts

`bin2md --corpus DIR` is one command. It runs the whole pipeline and prints
`batch: 8/8 ok`. On this case it takes about 0.06 s warm (0.29 s in the
plan's cold run).

$ bin2md --corpus "$W" </dev/null >/dev/null 2>"$W.log"; grep -qx 'batch: 8/8 ok' "$W.log"

It writes **7 artifact kinds**: 2 per source file and 5 per corpus.

| # | artifact               | per    | what it is |
|---|------------------------|--------|------------|
| 1 | `<src>.prg.md`         | file   | token stream: line 1 is a root JSON (source, sha256, artifact_type, degraded), then the markdown |
| 2 | `<src>.prg.jsonl`      | file   | cell stream: `{"k":"cell","s":sheet,"r","c","v","t"?,"a"?,"tbl"?}` plus `k=schema` and `k=file` meta rows |
| 3 | `schema.prg.json`      | corpus | `.tables[]` = `{id,file,sheet,sqlname,hdr_row,axis,shape,tbl,columns[]}`; each column is `{id,name,sqlname,type,col,fk[]}` |
| 4 | `insert.prg.sql`       | corpus | the BUILD script: DDL, `__num`/`__dt` generated repair columns, INSERTs |
| 5 | `schema.prg.sql`       | corpus | lean DDL to READ: names and types, one banner `-- FILE [SHEET]  hdr_row=N rows=M` per table |
| 6 | `join.prg.jsonl`       | corpus | `k=table`/`k=column` catalog rows plus one content row per scored column pair (jaccard, contain, verdict) |
| 7 | `case.prg.db`          | corpus | sqlite built from insert.prg.sql (`--corpus` forces `--with-rows`) |

$ test "$(ls "$W"/*.prg.md | wc -l)" -eq 8 && test "$(ls "$W"/*.prg.jsonl | grep -vc 'join.prg.jsonl')" -eq 8
$ for f in schema.prg.json insert.prg.sql schema.prg.sql join.prg.jsonl case.prg.db; do test -s "$W/$f"; done
$ test "$(stat -c %s "$W/schema.prg.sql")" -eq 12923

**It never ingests its own output.** The folder walk applies the artifact
filter once, in one place (`bin2md.c:2896`; the help text is at `bin2md.c:155`).
A second run finds 8 sources, not 37. The extract step is cached
(`"cached":true`), and the directory still holds 8 sources + 16 sidecars +
5 corpus files:

$ bin2md --corpus "$W" </dev/null >/dev/null 2>"$W.log"; grep -qx 'batch: 8/8 ok' "$W.log" && test "$(ls "$W" | wc -l)" -eq 29

## 2. Module map: one paragraph per module

**sniff.c, zip.c, xml.c — type detection and container read.**
`b2m_sniff` (`sniff.c:84`) picks the kind from the first bytes, not from the
file extension. zip.c and xml.c read the OOXML containers. Each sidecar's
root row records the kind that was detected:

$ head -1 "$W/Ops Review OCT 2024 v1.pptx.prg.md" | jq -e '.artifact_type=="pptx"' >/dev/null && head -1 "$W/TC_OTDEPT_100724.csv.prg.md" | jq -e '.artifact_type=="text"' >/dev/null

**xlsx.c, docx.c, pptx.c, pdf.c, csv.c (+ legacy.c) — per-format extract.**
Each extractor turns its format into `struct b2m_cell` rows plus markdown
blocks. External tools are spawned only through `proc.c` (posix_spawn):
- `pdftotext` for pdf (`pdf.c:398`, `pdf.c:467`)
- `soffice` for legacy .doc/.xls/.ppt (`legacy.c:167`)

Only xlsx cells carry a real A1 address in `.a`:

$ test "$(jq -s '[.[]|select(.k=="cell" and has("a"))]|length' "$W/2024-10 Flash Package.xlsx.prg.jsonl")" -gt 0
$ test "$(jq -s '[.[]|select(.k=="cell" and has("a"))]|length' "$W/TC_OTDEPT_100724.csv.prg.jsonl" "$W/Ops Review OCT 2024 v1.pptx.prg.jsonl")" -eq 0

**emit.c, mdtable.c, mdtext.c — the two streams.**
- emit.c owns the output buffer (`emit.c:11`) and number-likeness.
- mdtable.c and mdtext.c render tables and text into `<src>.prg.md`.
- The same cells are written as `<src>.prg.jsonl`. For one sheet row they
  look like this (Aurora r=4 = A5..C5):

$ jq -e 'select(.k=="cell" and .s=="Aurora" and .r==4 and .c==1) | .a=="A5" and .v=="4010" and .tbl==8' "$W/2024-10 Flash Package.xlsx.prg.jsonl" >/dev/null

**schema.c, schemadoc.c — header rows and `schema.prg.json`.**
- schema.c analyses every sheet: `b2m_sheet_analyze` at `schema.c:581`
  (section 4 below).
- schemadoc.c reads that analysis plus the join rows back in and writes the
  document. That includes `.columns[].fk[]`, filtered by `FK_MIN_THOU 500`
  (`schemadoc.c:61`).

$ jq -e '.tables[0] | .sqlname=="_2024_10_flash_package_xlsx_aurora" and .hdr_row==3 and .shape.rows==29 and .tbl==8' "$W/schema.prg.json" >/dev/null

**emitsql.c, ddlstrip.c — `insert.prg.sql` and `schema.prg.sql`.**
- emitsql.c writes the build script:
  - columns keep the type the source declared
  - a numeric-looking TEXT column gets an additive `<col>__num`
    (`num_repair`, `emitsql.c:337`)
  - the trailing-note extent clamp is at `emitsql.c:1650`
- The lean file is the same DDL with the generated bodies removed
  (`b2m_ddl_strip_generated`, `ddlstrip.c:45`).
- The banner that `--query` later parses is printed at `emitsql.c:2014`.

$ grep -qxF -- '-- 2024-10 Flash Package.xlsx [Aurora]  hdr_row=3 rows=29' "$W/schema.prg.sql"
$ sqlite3 "$DB" '.schema _2024_10_flash_package_xlsx_ot_detail' </dev/null | grep -q '"ot_of_dl__num" REAL GENERATED ALWAYS'
$ test "$(sqlite3 "$DB" 'select ot_of_dl, ot_of_dl__num from _2024_10_flash_package_xlsx_ot_detail limit 1' </dev/null)" = '25.9%|25.9'

**catalog.c, joincand.c, joingraph.c — `join.prg.jsonl` and fk.**
- catalog.c (`b2m_catalog_run`, `catalog.c:1847`) writes the DOMAIN as
  `k=table` and `k=column` rows. Without it, a table that joins nothing
  would be invisible.
- joincand.c scores every column pair: jaccard, contain, and a `verdict`
  that comes only from n_shared (`joincand.c:649`).
- joingraph.c drives the corpus phase:
  - `b2m_joingraph_publish`, `joingraph.c:337`
  - calls catalog at `joingraph.c:497` and schemadoc at `joingraph.c:576`
  - calls emitsql at `joingraph.c:617`
  - loads the db through `publish_db`, `joingraph.c:229`

$ test "$(jq -r 'select(.k=="schema")|.of' "$W/join.prg.jsonl")" = 'bin2md --join' && test "$(jq -s '[.[]|select(.k=="table")]|length' "$W/join.prg.jsonl")" -eq 47

**query.c — static sqlite, `--query` / `--query-loop`.**
- `b2m_query_main` (`query.c:816`) and `b2m_query_loop` (`query.c:869`) run
  SQL on the linked-in sqlite. `b2m_query_run` (`query.c:544`) writes the
  result as a cell stream:
  - r=1 is the header; it carries `src`/`col` origins
  - data starts at r=2
  - NULLs are omitted
- The address contract lives here (section 3).

$ bin2md --query "$DB" 'SELECT acct FROM "_2024_10_flash_package_xlsx_aurora" LIMIT 1' </dev/null | jq -se '.[0].r==1 and .[0].col=="acct" and .[1].r==2 and .[1].v=="4010"' >/dev/null

**bin2md.c — CLI and `--corpus` driver.**
- Parses the flags: `--corpus` at `bin2md.c:2754`, `--query-loop` at
  `bin2md.c:2789`.
- Walks the folder with the single artifact filter (`bin2md.c:2896`).
- Writes each artifact atomically next to its source (`artifact_dest`
  `bin2md.c:1394`, `artifact_write` `bin2md.c:1427`).
- Skips work on a fresh artifact (`artifact_is_fresh` `bin2md.c:1671`).

## 3. The address contract: rowid → `"a"`

**Rule.** A result cell gets `"a":"<A1>"` only when all of these hold:
1. The SELECT returns the base table's `rowid`, e.g. `t.rowid AS _row`.
   It is detected by `sqlite3_column_origin_name == "rowid"` at
   `query.c:631`–`query.c:637`.
2. That table's banner is found in `schema.prg.json`/`schema.prg.sql`
   (`banner_lookup` `query.c:107`, `schema_tbl` `query.c:333`).
3. The cell's origin table equals the rowid's table and no other alias of
   that table is in the query. This is the `same_tbl` test at
   `query.c:775`, behind the self-join guard at `query.c:671`.
4. The cell is a real column (`wcol > 0`).
5. The sidecar holds that cell (`sidecar_addr` `query.c:461`).

**The mapping is an ordinal, not arithmetic.**
- `sa_build` (`query.c:399`) walks the sheet's `k=cell` rows for that
  `tbl` and skips `r <= hdr_row` (`query.c:436`).
- Each new physical row adds 1 to the ordinal, and rowid N is the Nth such
  row.
- `a1_row = hdr_row + rowid` was measured wrong on 20 of 24 sheets
  (`query.c:170`). Here hdr_row=3 and rowid=1, but the cell is A5, not A4.

$ bin2md --query "$DB" 'SELECT t.rowid AS _row, t.acct, t.oct_actual FROM "_2024_10_flash_package_xlsx_aurora" t LIMIT 1' </dev/null | jq -se '[.[]|select(.r==2)] | .[0].a==null and .[1].a=="A5" and .[2].a=="C5"' >/dev/null

The rowid cell itself, computed columns, queries without rowid,
self-joins, and csv/pptx tables never get `a`:

$ test "$(bin2md --query "$DB" 'SELECT acct, oct_actual FROM "_2024_10_flash_package_xlsx_aurora" LIMIT 3' </dev/null | grep -c '"a":' || true)" -eq 0
$ test "$(bin2md --query "$DB" 'SELECT o.rowid AS _row, o.ot_hrs*2 AS x FROM _2024_10_flash_package_xlsx_ot_detail o LIMIT 3' </dev/null | grep -c '"a":' || true)" -eq 0
$ test "$(bin2md --query "$DB" 'SELECT a.rowid AS _row, a.acct, b.acct FROM "_2024_10_flash_package_xlsx_aurora" a JOIN "_2024_10_flash_package_xlsx_aurora" b ON a.acct=b.acct LIMIT 3' </dev/null | grep -c '"a":' || true)" -eq 0
$ test "$(bin2md --query "$DB" 'SELECT rowid AS _row, * FROM tc_otdept_100724_csv LIMIT 3' </dev/null | grep -c '"a":' || true)" -eq 0
$ test "$(bin2md --query "$DB" 'SELECT rowid AS _row, * FROM ops_review_oct_2024_v1_pptx_slide_10 LIMIT 3' </dev/null | grep -c '"a":' || true)" -eq 0

## 4. Header-row detection

`b2m_sheet_analyze` (`schema.c:581`) chooses the header by **filtering, not
scoring**:
- keep rows that are entirely labels and span at least 80% of the table
  width, then take the EARLIEST one
- refuse rows whose "labels" are mostly numbers with units (06/3.37)
- accept an empty corner cell (07/T-N.10)

The outcomes:
- `axis:"col"` (`hdr_row=-1`): a narrow key–value form. The code refuses
  to guess a header.
- headerless fallback (`hdr_row=0`): only when the chosen header would
  leave no data rows.
- `axis:"none"`: nothing qualifies.
- Otherwise `rows = maxr - hdr_row` is the data EXTENT (see limit 3) (`schema.c:943`).

On this case, sheets start at hdr_row 1, 2 or 3. Each region that splits a
sheet appears as its own `tbl` with `hdr_row:null` and zero columns (it is
SKIPPED in the DDL).

$ test "$(jq -r '[.tables[]|.hdr_row|tostring]|unique|join(",")' "$W/schema.prg.json")" = '1,2,3,4,null'
$ test "$(jq '[.tables[]|select(.file=="TC_OTDEPT_100724.csv" and .hdr_row==4)]|length' "$W/schema.prg.json")" -eq 1
$ test "$(sqlite3 "$DB" 'select count(*) from "_2024_10_flash_package_xlsx_aurora"' </dev/null)" -eq 28

## 5. fk / join emission

- joincand.c scores every cross-column pair into `join.prg.jsonl`.
- schemadoc.c keeps a pair as an fk only if `jaccard >= 0.5`
  (`FK_MIN_THOU 500`, `schemadoc.c:61`, applied at `schemadoc.c:663`).
- It writes the fk as `{column, name, join, jaccard, shared}`. `.join` is a
  quoted `"table"."col"` you can paste straight into `ON`
  (`schemadoc.c:1154`).
- On this case: 198 fk entries. Aurora.acct joins the other five
  Aurora/Millbrook/Ridgefield sheets at jaccard 1 and joins MB Sage Map's
  `epicor_acct` at 0.958.

$ test "$(jq '[.tables[].columns[].fk|length]|add' "$W/schema.prg.json")" -eq 198
$ jq -e '.tables[0].columns[0].fk | length==6 and .[0].join=="\"_2024_10_flash_package_xlsx_millbrook\".\"acct\"" and .[5].jaccard==0.958' "$W/schema.prg.json" >/dev/null

## 6. Known limits (measured)

1. **Non-xlsx cells have no address.** csv/pptx/docx/pdf sidecar cells have
   no `.a`, so no `--query` cell from those tables is addressed (§2, §3).
   The answer stays correct, but it cannot be written back to a cell.
2. **Exact-key joins under-match.** `OT detail.dept` ("Packaging 2nd") and
   the csv's `description` ("PACKAGING 2ND SHIFT") name the same
   departments:
   - exact `=` matches **0** rows
   - `lower(trim(..)) LIKE ..||'%'` matches **31**
   - schemadoc emits **no fk** for that column, because the jaccard of the
     exact values is below 0.5

   Widen ON before you trust a COUNT.

$ test "$(sqlite3 "$DB" 'select count(*) from _2024_10_flash_package_xlsx_ot_detail o join tc_otdept_100724_csv c on o.dept=c.description' </dev/null)" -eq 0
$ test "$(sqlite3 "$DB" "select count(*) from _2024_10_flash_package_xlsx_ot_detail o join tc_otdept_100724_csv c on lower(trim(c.description)) like lower(trim(o.dept))||'%'" </dev/null)" -eq 31
$ jq -e '.tables[8].columns[1] | .sqlname=="dept" and (.fk|length)==0' "$W/schema.prg.json" >/dev/null

3. **`.shape.rows` is an extent, not a row count.** Aurora has
   `hdr_row=3 rows=29`, but the db holds 28 rows: blank sheet rows inside
   the extent load as nothing. Use `count(*)`, not `.shape.rows`, as the
   number of rows.

$ test "$(jq '.tables[0].shape.rows' "$W/schema.prg.json")" -eq 29 && test "$(sqlite3 "$DB" 'select count(*) from "_2024_10_flash_package_xlsx_aurora"' </dev/null)" -eq 28

4. **Self-joins and computed columns are never addressed.** This is on
   purpose: a wrong address is worse than no address (`query.c:671`,
   `query.c:775`).

## 7. Layering: bin2md runs no prg code

bin2md is the bottom layer. It knows nothing about prg:
- every `prg-*.sh` mention in `src/` is inside a comment (query.c 177, 179,
  389, 534, 535, 586; joingraph.c 59; bin2md.c 1525)
- it spawns only `pdftotext` and `soffice`, through `proc.c`

prg (cluster `.github/skills/prg`) calls bin2md. The reverse never happens.

$ test -z "$(rg -n 'prg-[a-z]+\.sh' "$S" | rg -v ':\s*(\*|//|/\*)' || true)"
$ test "$(rg -l 'posix_spawn' "$S" | xargs -n1 basename | sort -u | tr '\n' ' ')" = 'proc.c '

## Cleanup

$ rm -rf "$W" "$W.log"
