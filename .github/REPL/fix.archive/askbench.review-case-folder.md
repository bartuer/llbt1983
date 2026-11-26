# askbench review case folder — what is what, how to read it

Plan 73, phase K (`review-set.sh`). One folder per case under
`/workspace/askbench-review/iter1/<id>/`. The example below is
`t15595cv-20e52b7f`; every field, count and value shown came from a command
run on that folder (2026-10-03, c12).

## The tree, in pipeline order

```
<id>/
  joins.jsonl          (1) H  join_mine.py  : the scored join edges bin2md found
  jgold/jN.sql         (2) J  join_gold.py  : SQL for each gold question (an LLM writes it)
  jgold/jN.rows.json   (2) J                : that SQL run with bin2md --query (the facts)
  jgold.json           (2) J                : one record per jN = query + sql + rows + addr
  questions.jsonl      (3) I  ask_pick.py   : the picked questions c1,c2 (each points at a jN)
  suite.json           (4) emit.py          : the eval set (CopilotData shape), one test per cN
  cN/answer.json       (5) prg-ask.sh       : what prg answered (stream, SQL, cells)
  cN/prg-ask.err       (5)                  : prg stderr (empty = clean)
  cN/grade.l2.json     (6) grade-l2.sh      : the L2 (SQL/JSON) grade
  cN/l2.err            (6)                  : grader stderr (empty = clean)
  cN/show.txt          (7) show.sh          : a readable view of 5+6 (start reading here)
```

Gold (1–3) comes before the run (5); the run (5) comes before the grade (6). Gold is
produced without seeing prg's answer, and the grade is computed from addresses only.
An LLM is used only in steps 2–3, to write the question text and the SQL. Every gold
**value** is a row that `bin2md --query` returned from the case DB
`files/case.prg.db`.

## How to read it (5 minutes)

1. **`questions.jsonl`**: one line per question. Read `.query` (what the user
   asks), `.join.files` (the files a correct answer must use), `.join.class`
   and `.join.sql` (the gold join). `.fids` names the `jgold/jN` it came from.
   `cN` maps to `jN` (here `c1→j1`, `c2→j2`).
2. **`jgold/jN.sql`, then `jgold/jN.rows.json`**: the gold join and its result.
   Rows use the `bin2md --query` jsonl shape `{r,c,v[,a]}`. `r:1` is the
   header row, which carries `src` (table) and `col`. Columns `_row_*` are
   SQLite rowids. Rows from an xlsx table carry an A1 address in `a`. PDF and
   docx rows carry none; they are addressed by `{tbl,r,c}`.
   Check one row by hand:
   `bin2md --query <case>/files/case.prg.db "SELECT rowid,subject FROM <tbl> WHERE rowid=9"`
   → `014-008` at `a:"A10"`, the same as j1.rows.json r2.
3. **`cN/show.txt`**: the case viewed through the three grader layers:
   - `== STREAM`: every answer address, linked to the `prg.jsonl` line in bin2md's
     output it came from (L1, the stream).
   - `== SQL`: the SQL prg ran, row count, table (L2 input).
   - `== CELLS`: answer cells grouped by the file's role in the case.
   - `== GRADE`: the L2 verdict and its reason, then one `miss` line per gold
     address that prg did not return. Xlsx misses print as `file!Sheet!A1 = v`,
     PDF/docx misses as `file tblN rRcC = "v"`. `l3 (not graded)`
     means no Office.js run yet.
4. **`cN/grade.l2.json`**: the numbers behind the GRADE block.

## Field glossary

### joins.jsonl (phase H; no model involved; 36 lines here)
`{a:{file,tbl,col,name,type}, b:{…}, shared, jaccard, xtype, xname, exact_n, norm_n, norm, score, src}`
- `a`/`b`: the two sides of the join. `col` is the SQL column; `name` is the
  original header (`Subject` vs `Subject #`).
- `src`: `fk` = a bin2md `.tables[].columns[].fk[]` edge. `type` = a
  string×string pair with no fk, kept only if the normalised join returns rows.
  Here: 5 `fk`, 31 `type`.
- `exact_n` / `norm_n`: rows joined on `a=b` and on
  `upper(replace(replace(x,' ',''),',',''))`, i.e. actually run in SQLite.
  An fk edge that joins 0 rows is dropped.
- `xtype`: the two files have different extensions (pdf↔xlsx). `xname`: the
  headers differ. `norm`: the join only works after normalising (exact 0, norm > 0;
  this is the clinic NAME↔Patient case).
- `score = 2·xtype + 2·xname + 3·norm + 1·pdf + (n_files−2)`: the hardness bar.
- `shared`/`jaccard`: bin2md's fk overlap. They are null for `type` edges.

### jgold.json (phase J): an array, one record per jN
`qid, query, why, model, cached, sql, rows, addr[], files[], tables[], edge`
- `addr[]`: the gold cells. Xlsx cells are `{file,sheet,a,v}`; PDF/docx cells are
  `{file,tbl,r,c,v}`. These are what the grader looks for.
- `edge`: the joins.jsonl line the SQL was written on.

### questions.jsonl (phase I): what the bench asks
`id, workbook, qid, query, fids, why, model, cached, challenge, join{files,sql,score,class,edge,exact_n,norm_n,jgold}`
- `id` drops the dash in the version suffix (`t15595cv20e52b7f`); folder names keep it.
- `challenge:true`: the question passed the join-hardness bar (G7–G9).
- `join.jgold` → `<case>/jgold.json`. This was a `/tmp` path before 8ab755f.

### suite.json (emit): the deliverable eval set
`{tags, tests[]}`, one test per question, id `<id>.cN`:
- `properties.query / workbook / groundingFiles`: the prompt, the workbook to
  open, and every file in the case folder.
- `properties.metadata.askbench`: `case, qid, fids, gold[], gold_file,
  negatives[], join, challenge, model, why, questions_src`. `negatives` are the
  case's `unrelated` files; an answer must not cite them.
- `properties.grader`: CopilotData assertions. `ContainsAnswer` checks that a
  gold value appears in the chat or the sheet diff. `Has` checks a gold A1 cell in the
  workbook. Only xlsx gold has A1, so only xlsx gold gets `Has` (here G1/H2,
  G3/H4 for A10/B10; G5/G6 are the PDF values, ContainsAnswer only).
- `properties.officejs_check`: the L3 (ctxcore) checker. It runs Office.js,
  reads sheet `ctxcore`, and checks that each xlsx gold address is cited there.

### cN/answer.json (prg's answer)
`intent, schema, sql[], token_stream[], cells[], uncovered[], timing_ms, artifacts_dir, ask_dir`
- `sql[]`: `{q,file,sheet,table,sql,sql_file,rows_returned,rows_total,truncated}`.
- `cells[]`: `{q,r,c,v,src,col,file,sheet[,a]}`, the addressed cells from
  `bin2md --query … SELECT rowid AS _row,…`. 106 here; 79 carry `a`.
- `token_stream[]`: `{arm,file,line,text}` lines from the `.prg.md` files (198 here).
- `ask_dir`: prg's run directory. `replay` re-executes it.

### cN/grade.l2.json (L2 = SQL/JSON layer)
- `per_source{file:n}`: answer cells per file. `by_role`, `starting`, `refs`,
  `target`, `unrelated`, `undeclared`: the same cells counted by the file's role in
  the case's `meta.json`.
- `has_starting` / `has_refs`: how many files the case has with that role.
- `recall`: gold addresses hit / all gold. `hit[]` / `miss[]` list them as `{fid,addr}`.
- `per_file_recall{file:r}` over `join_files`: the challenge check.
- `replay`: re-running the ask dir gives the same cells (PASS / FAIL / n/a).
- `verdict` + `why`: the first failing check, in this order:
  no join gold → **single-source** (a join file has recall 0) → unrelated
  cells > 0 → no cells → refs=0 → starting=0 → replay FAIL → any miss → PASS.

## Worked example: t15595cv-20e52b7f c1

- Ask: per subject in the Enrollment tab, compare the August monitoring-letter
  status with `Current status`.
- Gold join: the pdf↔xlsx edge `Subject`↔`Subject #`, with `xtype+xname`, `exact_n`=12 and
  score 5. j1 returns 1 mismatching subject: 014-008, Enrollment A10/B10 ↔ PDF
  tbl2 r9 c5/c7 `Enrolled - off study`, `14-MAR-2025 / PD`.
- prg ran a single SQL on the xlsx Enrollment table only (`00.sql rows=27`).
  It returned 106 cells, all from the xlsx (role `target`).
- grade: `recall 0.25` (A10 hit; B10 and both PDF cells missed).
  `per_file_recall` = xlsx 0.5, pdf 0, so the verdict is **`FAIL single-source: per-file recall 0 on
  …FollowUpLetter_12AUG2025.pdf`**. Replay PASS: prg is deterministic, it is
  just not joining.

That pattern (prg answers from one file and gets L2 FAIL single-source) holds for all 10
iter1 questions. Measuring that gap is the purpose of the challenge bench.

## The 5 iter1 cases

| id | qid | class | join files |
|----|-----|-------|-----------|
| t1145v2 | c1 | xtype+xname+norm | MS-9912.pdf ↔ Press brake comparison AFE 24-06.docx |
| t1145v2 | c2 | xname | Press brake … docx ↔ Parts washer comparison FINAL v3.docx |
| t15595cv20e52b7f | c1,c2 | xtype+xname | Screening and Enrollment Log.xlsx ↔ FollowUpLetter_12AUG2025.pdf |
| t15619v1 | c1 | xtype+xname | GW_Levels_MASTER_v3.xlsx ↔ 2015-2020_ARCHIVE.xls ↔ FieldMaps.csv |
| t15619v1 | c2 | xtype+xname | MASTER_v3.xlsx ↔ ARCHIVE.xls |
| t16378v1 | c1,c2 | norm | Use error to hazard trace….xlsx ↔ AMB-200 Use Related Task Analysis….xlsx |
| t22878v2 | c1 | xtype+xname+norm | UNBILLED_DISCH_RPT_100824.csv ↔ Unbilled Tracker MASTER.xlsx |
| t22878v2 | c2 | xtype+xname+norm | UNBILLED_DISCH_RPT_100324.csv ↔ Unbilled Tracker MASTER.xlsx |

Known review issue (room 20261003T114954Z-0b665d): the two t22878v2 questions
are the same question asked of two csv snapshots.

## Commands to reproduce

```bash
C=/workspace/askbench-review/iter1/t15595cv-20e52b7f
jq -r '[.qid,.join.class,(.join.files|join(" | ")),.query]|@tsv' $C/questions.jsonl
cat $C/jgold/j1.sql; jq -c 'select(.r==2)' $C/jgold/j1.rows.json
jq -c '{verdict,why,recall,per_file_recall}' $C/c1/grade.l2.json
cat $C/c1/show.txt
jq -r .src $C/joins.jsonl | sort | uniq -c
jq -c '.tests[0].properties.grader.assertions|to_entries|map(.key+":"+.value.function)' $C/suite.json
```
Scripts: `.github/skills/askbench/{join_mine.py,join_gold.py,ask_pick.py,emit.py,grade-l2.sh,show.sh,review-set.sh}`.
