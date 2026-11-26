# prg skill: cluster vs ssg_agent (2026-10-03)

- **C** = `/workspace/cluster/.github/skills/prg`, at cluster `bd135f9` (2026-10-02)
- **S** = `/workspace/ssg_agent/.github/skills/prg`, at ssg_agent `f2ef3d5` (2026-10-02)
- Full diff: [`prg.diff`](prg.diff). It is `diff -ruN -x __pycache__ C S`: 9099 lines covering 63 files (`-` = cluster, `+` = ssg_agent).

**Bottom line:** the two copies have forked in both directions, and neither one contains the other.

- **ssg_agent is ahead on the JOIN/corpus pipeline.** That work came from plans 260, 261, 264 and 267: the join model, DAG checking, the gate runner, sim-cases and ctxcore. It also has more regression benches.
- **cluster is ahead on the SQL/address-verification tools** from plans 06 and 07: preflight, schema, roundtrip, sameanswer, typefind and the no-address-math checks. It also has the `prg-join.sh shapes` verb and a few SKILL.md sections.

Only one change has been synced both ways: the SQL leg port from bin2md `3f3f205` (cluster `c9229f7` matches ssg_agent `d7c54f3`). Plan 06 item 6.2 called for a single canonical prg ("full convergence"), and `bench/assert-fork-drift.sh` exists to guard against exactly this drift. It is now itself one of the files that differ.

## Files only in one tree

| only in **cluster** (11) | what it is |
|---|---|
| `prg-preflight.sh` / `prg-preflight.py` | preflight bundle a model gets before writing SQL (plan 06 item 3.2) |
| `prg-schema.sh` | cuts a bin2md SQL corpus down to what a model needs to write the query |
| `prg-roundtrip.sh` | worked example: question → SQL → answer → A1 → cell (07 A.4) |
| `prg-sameanswer.sh` | check a typed column must pass before it may exist (07 T.1) |
| `prg-typefind.sh` | writes type defects back into the next extraction run |
| `prg-noaddrmath.sh` | fails on any A1 address that was computed rather than read (07 A.2) |
| `prg-noaddr-nonxlsx.sh` | checks non-xlsx sources refuse to supply an A1 address (07 A.3) |
| `jq/column-shapes.jq` | backs the `prg-join.sh shapes` verb |
| `schema/__pycache__/` | stray build artifact; should be git-ignored, not ported |

| only in **ssg_agent** (21) | what it is |
|---|---|
| `ctxcore.sh`, `ctxcore-sync.sh` | the ctxcore corpus shell, kept as one source synced to OfficeAgent (267 G.3) |
| `bench/run-gates.sh` | runs every verdict-emitting gate; non-zero if any fails (264/1.1) |
| `bench/assert-join-dag.sh`, `assert-join-finding.sh`, `join-finding/`, `join-rank-bench.sh` | join pipeline facts and ranking (261) |
| `bench/assert-symlinked-sidecars.sh`, `assert-no-self-ingest.sh` | sidecar discovery uses `-xtype f`; the pipeline must not read its own output |
| `bench/assert-sweep-parity.sh`, `assert-sweep-vs-sqlite.sh`, `assert-graph-parity.sh` | schema-graph sweep vs SQLite (6.19) |
| `bench/assert-min-shared-monotone.sh`, `skew-pooled.sh`, `skew-scaling.sh` | postings² blow-up measurements (6.12) |
| `bench/assert-export-shape.sh`, `assert-grep-c-lint.sh` | output-shape and lint checks |
| `bench/sim-cases/` + `sim-cases-mine.sh` | 10 cross-document JOIN + CAST microcosmo cases (267 L) |

## Files in both trees with different content (32)

Counts are lines from the plain `diff`: `<` is cluster-only, `>` is ssg_agent-only.

| file | `<` C | `>` S | substance |
|---|---|---|---|
| `SKILL.md` | 48 | 147 | **S** adds *Recipe K* (prg-join: SCHEMA → MODEL → DAG → RUN, plus traps on `k=trunc`, `vacuous_dag` and self-ingest) and the `run-gates.sh` "never pipe it" note. **C** keeps the operation→producer routing table, the tool-gap table, the bin2md `--cells` key glossary, and the awk-mangling trap with `$`-free `cut` forms. |
| `prg-case.sh` | 29 | 233 | **S** adds an access-path routing verb (covers the 249/18,035 = 1.4% unindexed residue), counts inputs rather than artifacts, `sheets` opt-in (`--with-sheets`), and PRG_XTRACE. |
| `prg-source.sh` | 35 | 181 | **S** adds an mtime tolerance in `prg_is_stale`, the "stale sidecar is a to-do" refresh path, and the opt-in `PRG_XTRACE` execution trace. |
| `prg-join.sh` | 116 | 133 | **C** has the `shapes` verb and `edges --rebuild`. **S** has `model` (context-budgeted JSONL), `run`, `-xtype f` sidecar discovery, and persisting the pruned edge set (261 6.1/6.3). |
| `jq/join-candidates.jq` | 169 | 187 | **S** fixes near-miss pairs going missing silently (`NAME` vs `Patient`, `Dis Dt` vs `Disch Dt`). |
| `jq/table-schema.jq` | 53 | 28 | **C** groups by (sheet, tbl) as catalog.c does (06/5.9). **S** took the "rows end at first .a gap" change (260 T1), reverted it, and kept the rest. |
| `jq/join-run.jq` / `select.jq` / `silo-schema.jq` | 16/11/1 | 0/10/16 | follow-on changes to the join and silo dialects |
| `prg-silo.sh` | 5 | 14 | **S** fix: a cell is `(.r and .c)` non-null rather than `has("k")\|not`. The old test returned no cells, silently, on bin2md sidecars (261 WI 6.24a). **This is a real bug fix cluster is missing.** |
| `prg-corpus.sh` | 1 | 10 | **S** adds small coverage-counting corrections |
| `bench/case-bench.sh` | 1 | 151 | **S** adds the WI 6.24 regression checks and `--with-sheets` |
| `bench/assert-fork-drift.sh` | 49 | 1 | **C** has the 06/6.5 content-identity check (full convergence); **S** lacks it |
| `bench/assert-wpx-commands.sh` | 28 | 5 | they differ in which wpx command set they check |
| `README.md` | 4 | 0 | **C** lists three extra tool-map rows (prg-join structure, `sql` skill, `prg-addr.sh` write-back) and exit code 3 |
| `bench/README.md` | 0 | 1 | **S** documents `sim-cases/` |
| 10 tools: `prg-bench`, `cyclic`, `graph`, `leg`, `log`, `minidx`, `regress`, `seed`, `seed-cases`, `trace` | 0 | 4 each | **S** only adds the line `. prg-source.sh` so `PRG_XTRACE` works; harmless |

Identical in both trees: `prg-addr.sh`, `prg-llm.sh`, `prg-lsp.py`, `prg-pairwise.py`, `prg-crashwatch.sh`, `prg-when.sh`, `silo-boundary-contract.sh`, and `schema/`.

## Suggested way to converge (not done here)

1. Take S as the base for the shared tools: `prg-source`, `prg-case`, `prg-join`, `prg-silo`, the `jq/*` files and the 10 xtrace one-liners.
2. Then port the cluster-only pieces into it:
   - the 7 plan 06/07 tools;
   - `jq/column-shapes.jq` and the `shapes` verb;
   - the SKILL.md routing, gap and glossary tables and the awk trap;
   - the README rows;
   - the 06/6.5 check in `assert-fork-drift.sh`.
3. Re-run `bench/run-gates.sh` and `bench/assert-fork-drift.sh` in both repos.
4. Do not port `schema/__pycache__`.
