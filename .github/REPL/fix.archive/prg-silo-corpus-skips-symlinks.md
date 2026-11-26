# prg-silo corpus skips symlinks; prg-ask exit 5 also killed the rg/jq/parallel token stream

Plan: `.github/REPL/81.prg.ask.precise-sql.org.txt` Phase K (K.1-K.7). Date: 2026-10-08.

## Symptom
In the h4.28 r2 onx traces (on c04, c05, c06 and c17), 10 of 28 onx cases got `prg-ask` exit 5 with
`bin2md --corpus failed`:

| outcome | cases |
|---|---|
| P | 1032, 2112.01, S3-18618, S3-19573 |
| F | 2111, 2051.02 |
| E60 / E605 | 9072, 2061, S3-3508, S3-7371 |

The agents recovered by running `cp` and asking again, which used up their 60 s / 605 s budgets.
In all 10 traces jq=0 and rg=0: the token stream never ran.

## Root cause
1. Agents stage their inputs as `/tmp/<x>_docs/` folders of **symlinks**. `prg-silo.sh corpus_find` used
   `find -type f`, which skips symlinks. OUT was empty, `bin2md --corpus` failed, and `prg-ask.sh:78` ran `|| exit 5`.
2. A pdf/docx-only corpus makes bin2md rc 0. It writes `*.prg.md` + `*.prg.jsonl` but no `case.prg.db`
   (there is no table). prg-silo required the db, so it reported a failure (exit 5) even though the artifacts were good.
3. The exit 5 at line 78 came before the `prg-raw.sh` background job (rg/jq/parallel). That search does not need a db,
   but it died too. Precise mode (`PRG_ASK_PRECISE`) also replaced prg-raw with a 2000 B `.prg.md` dump.
4. The `prg-raw.sh --ledger` walk used the same `find -type f`, so linked files were missing from the ledger.

## Fix
- K.1 `prg-silo.sh` corpus_find: `find -L`. It tolerates loop rc 1 and prints a named empty-OUT error
  ("no regular file under DIR (after following links)").
- K.2 `prg-silo.sh`: if bin2md returns rc 0 and wrote artifacts but no `case.prg.db`, that counts as success:
  `.built` gets `nodb=1` and stderr gets a note. Exit 5 happens only when bin2md fails or OUT has no artifact.
- K.3 `prg-raw.sh --ledger`: `find -L`.
- K.4 `prg-ask.sh`: a corpus failure or a missing db is not fatal. The ask switches to `meta.mode=tokens-only`
  (with `why`), leaves the SQL arm empty and keeps the full token stream plus the ledger. Exit 0.
  ask-fit is skipped because it would empty the token stream, which is the whole answer here.
- K.5 `prg-ask.sh`: the prg-raw job now starts right after INTENT, before the schema/plan/SQL steps, so rg/jq/parallel
  overlap with the db query. It runs under `timeout ${PRG_ASK_RAW_S:-20}` and only whole JSON lines are kept.
  A nonzero rc sets `meta.token_stream_rc`; rc 124/137 also sets `meta.token_stream_timeout=1`; neither one is fatal.
  Empty TERMS fall back to the keyword terms. Precise mode runs the same search, plus the small `.prg.md` form lines.
  `timing_ms` gets `raw_start`, `raw_end` and `sql_end`.

## Tests / measurements
Measured on CPC-bazho-6YW5D on 2026-10-08. The fixture is the 2061 case files.

| check | before | after |
|---|---|---|
| ask-link.test.sh | 5/7 (links.rc=5 on a pdf-only link folder) | 20/20 (adds nodb, xlsx->db, ledger, tokens-only ask, precise concurrent, raw timeout) |
| b4-recalc.test.sh | 11/11 | 11/11 |
| ask-groups / f84-carry | green | green (91/91, 4/4) |
| ask-budget-loop, ask-cut, ask-join-skip, ask-keyword-budget, ask-plan-shape, ask-check | 3/2/2/4/3/0 FAIL on HEAD | the **same** FAIL ids (pre-existing, not from this fix) |
| prg-ask on a pdf+txt symlink folder (no db) | exit 5, 0 tokens | rc 0, mode tokens-only, 105 -> 50 token lines, 0.75 s |
| prg-ask when bin2md itself fails | exit 5 | rc 0, mode tokens-only (why "corpus build failed"), DIR arm tokens |
| prg-ask ledger on the link folder | 0 rows | 2 rows (covered_by artifact) |
| 2061 ask wall, default (warm) | 2.85 s | 2.75 s |
| 2061 ask wall, PRG_ASK_PRECISE=1 | 1.89 s (token stream skipped) | 2.75 s (+0.86 s <= PRG_ASK_RAW_S=20; raw_start 112 ms < sql_end 1732 ms) |

Open: K.8 (rerun the 10 bug-hit h4.28 r2 onx cases with ssg-sim pair_bench.py `--tag h4r2fix`) is a separate bench task.
