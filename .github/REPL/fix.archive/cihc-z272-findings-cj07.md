# cihc z272 findings (cj07_ctx_debugger, 2026-10-07)

Covers: the root cause of the 0-pass rate after the refactor, the `cli eval --ls` fixes,
the gaps left in askbench-eval, and the grader and runner problem classes.
Room: cih. Plans: ssg_agent `.github/REPL/272.cih.hillclimb.org.txt@578e800`,
OfficeAgent `.github/REPL/53.ctxcore.devloop.org.txt@6ffc99cf1dd`,
AL `.github/REPL/04.cihc.grader.org.txt@13db4021f`.
Aggregated taxonomy: OfficeAgent `.github/REPL/fix.archive/cihc-taxonomy.md@6ffc99cf1dd`
(cj08 base + cj06 + this file's G/R rows).

## Measured state (askbench-eval @92302f30, `cli eval --ls 'cihc.z272*'`)

| iter | PASS/n | ERR | note |
|------|--------|-----|------|
| onx.r1 | 16/24 | 0 | best of best |
| onx.r2 | 13/24 | 0 | |
| onx.r3 | 12/24 | 0 | the r3 legs ran 0844Z as an onx-only rerun (see R1) |
| on.r1 / r2 / r3 | 14 / 13 / 10 of 15 | 0 | r3 partial (see R3) |
| off.r1 / r2 / r3 | 1 / 2 / 3 of 15 | 0 | r3 partial; rule: do not bench off anymore |

Raw run dirs (`run` field in each ledger row):
`cj04:/workspace/ssg-sim/pair_z272_2026-10-07T064413Z`,
`cj02:/workspace/ssg-sim/pair_z272_2026-10-07T070104Z` (+084400Z),
`cj03:/workspace/ssg-sim/pair_z272_2026-10-07T070335Z` (+084402Z).
Dropped attempts: `065303Z`, `065326Z` (adapter EOF, see F1).

## F1. Root cause of the "0 pass after the refactor" (fixed)

- Symptom: `cli eval --ls` showed `0/0` (or 0/16 with ERR 16) for z272. `0/0` means no
  graded row at all, not a 0 % pass rate.
- Cause 1 (data): the reading clone of askbench-eval was stale at `797baf55`
  ("272 Z: drop z272 shards cj02/cj03 (adapter EOF: root adapter, no runuser) -- rerun").
  That commit keeps `meta.json` but deletes the ledgers, so the iter exists with 0 rows.
  It is 6 commits behind `92302f30`, which has the rerun ledgers.
- Cause 2 (runner, first attempt): the adapter refuses to run under a uid that is not
  its owner (wwwrootsdx ownership check), and the wserver leg starts it as root.
  `ssg_agent/.github/skills/ssg-sim/wserver_leg.py:78-80` runs `Popen(..., stderr=subprocess.DEVNULL)`,
  so the refusal message is thrown away and the only visible symptom is "adapter EOF".
- Fix landed: cluster `562bf60` makes `eval-ls` print a WARNING on stderr when askbench-eval
  is behind upstream. `8ff5718` shows 0/0 as `-` plus a note. The runner part is open as R4.

## F2. `cli eval --ls` (cluster `bin/eval-ls.py`, single writer cj07; test `.github/REPL/test/80.eval-ls.test.sh` PASS)

| commit | change |
|--------|--------|
| 4c4cf87 | SIGPIPE -> SIG_DFL: `cli eval --ls \| head` no BrokenPipeError |
| a5cb265, e820dd5 | data split into `cases` (cd@sha) and `run` (box:dir) |
| 8ff5718 | 0/0 -> `-` + stderr note |
| aac720c | repo labels `OA:`/`AL:`/`CD:`/`prg:` (c13 diff merged) |
| 562bf60 | WARN when askbench-eval is behind origin |
| 4560ee2 | run column lists every restart dir per box; `CPC-bazho-*` hostnames -> fleet box (fleet-ips.json `hostnames`) |

How to read the labels: `cases=CD:98d61b8d62` is a CopilotDatasets commit (the case set),
not an askbench commit. `run=cj04:/workspace/ssg-sim/pair_z272_...` is the raw run dir on that box.
The graded ledgers are in `/workspace/askbench-eval/<iter>/shard.<box>/ledger.jsonl`.

## F3. Gaps left for askbench-eval (desire cih 091008Z-706f20)

1. Per-run meta: one iter dir holds several runs (restarts, reruns). meta.json has one `started_utc`/`owner`.
2. Write a `status` field instead of deleting the ledgers (`797baf55` left meta without rows).
3. `n_expected` in meta: a partial run (on.r3 / off.r3 at 15 of 24) looks complete.
4. Write the fleet box name, not the CPC hostname (`owner: CPC-bazho-TIUWJ` = cj02, O8YT8 = cj03, WDPYH = cj04).
5. A `ts` on every ledger row.
6. A preflight before the bench (adapter uid, services, ctxcore sync).
7. A failed push must fail loudly.

## F4. Grader and runner classes (cih 091815Z-5fc86a; tasks 092337Z-507389, 092743Z-927e5e)

Grader code: AL `origin/dki_research/cihc-grader@b2998e264`,
`utils/eval-vnext/src/eval-packages/excel-cihc-grader/`. OA twin:
`OfficeAgent/agents/excel-agent/eval/cihc/cihc-bench.py` (`AL_GRADER=DIR` routes `--regrade` to AL;
`grade()` L247, `verdict()` L283). Owner: cj02_80_lanes (AL plan 04: the only writer of excel-cihc-grader).
Note: the 272 map names c13 for row 4. The routing follows plan 04.

| id | case | z272 onx r1/r2/r3 | signature | where | fix | est. cases recovered |
|----|------|-------------------|-----------|-------|-----|----------------|
| G1 | S2/soc-11-9072.00_task-21415_cv-be521f30 | F/F/F (recall 0.0) | gold `OCCUPANCY %` Actual 72.4 (source cell "72.4"); agent writes 0.724 formatted as % | `lib/grade_case.py` `value_matches_rule` L98-136 (regex L131) | compare x100 when the cell is %-formatted, or when the value is <=1 and gold >1 | up to +1 per repeat |
| G2 | S1/CIH-04 | F/F/F | ground_truth Decision `oneOf [Review, Needs review, Manual review]`; agent writes "Review required - no approval rule specified" | `value_matches_rule` oneOf L112-115 (exact, case-insensitive) | a prefix/word match in the grader, or `containsAny` in gold (check the rule intent; gold lives on cj02 `/workspace/datasets/Context_Intelligence_Harness_Eval_Set_-_10_Cases/ground_truth/CIH-04-ground-truth.json`) | up to +1 per repeat |
| G3 | S1/soc-19-1032.00_task-203_v1 | P/F/F | agent table has no `Plot` header; `header_columns` L149 raises `KeyError("Missing column for 'Plot'")` at L170; `grade.py verdict` L203 only knows PASS/FAIL | grader | catch the error and return ERROR with reason "missing column Plot" (or FAIL with a reason). Must not crash | 0 (honest denominator) |
| R1 | the onx.r3 legs (0844Z) | - | rerun legs write their traces under `r1/` while the ledger says r3 | `ssg-sim/pair_bench.py:243` `for r in range(1, repeat+1)` | `--repeat-offset N` | 0 (labels) |
| R2 | every iter | - | one iter dir = many runs, meta describes one | pair_bench writer + askbench-eval | meta `runs[]` | 0 |
| R3 | on.r3, off.r3 | - | 15/24 looks complete | same | meta `n_expected`, `status=partial\|complete` | 0 |
| R4 | dropped 065303Z/065326Z | all ERROR | adapter refuses the root uid; stderr goes to DEVNULL; only "adapter EOF" is visible | `wserver_leg.py:78-80` | runuser the owner uid, keep stderr, preflight | prevents a lost run |
| R-POLLCAP | S3-18618, S3-3508 (r3, 084400Z) | F | 100 polls with busy=true (~310 s), then graded recall 0 | pair_bench poll loop | poll until idle, or mark TIMEOUT (cih desire 092056Z-a6ff1a) | up to +2 on r3 |

Net: G1+G2 give at most +2 per repeat (18/15/14 of 24). The gate still fails without the
ctxcore writer fix (OA plan 53 W, `1c5acb00562`).

## Round-1 lanes (cih progress 092756Z-e1034d)

- G1+G2+G3: task `092337Z-507389`, cj02_80_lanes on cj02 WSL. Regrade only, no new bench.
  It had no worker because cj02 `/workspace/OfficeAgent` was dirty (`yarn.lock`), and the gate requires
  a clean checkout (`cluster/bin/room_gate.py:56`). Pointer sent in 092756Z-50e318.
- R1-R4 + R-POLLCAP: task `092743Z-927e5e`, cj04_271_pair on cj04 (ssg_agent).
- eval-ls display of `status`/`n_expected`/`runs[]`: cj07, after 927e5e.
- Next hc bench: `092337Z-d74f81`, cj03_52_cihc, onx only (rule), after the regrade.
- Integrate: `cli eval --ls 'cihc.z272.onx*'` after the regrade, then an onx-only re-Z.

## F5 cih FAIL/ERROR debug data (askbench-eval cihc.debug, 2026-10-07)

- **Index:** [cihc.debug/index.md](https://dev.azure.com/ardincubation/Succinct/_git/askbench-eval?path=/cihc.debug/index.md&version=GBmain), askbench-eval c8569cf9. It lists all 349 FAIL/ERROR ledger rows (iters b2, b2s1, hc.write, z272, z79), and every row links to its folder. All 31 boxes have pulled it.
- **Collector:** cj04_271_pair owns it: cluster `.github/skills/askbench/cihc/debug-collect.py`@7f60c4a. Each box ran it over its own runs; `--index` rebuilds index.md.
- **Folder contents** (`cihc.debug/<iter>/<scen>__<case>/`):
  - `row.json`;
  - `<ts>_<hash>.response.json` and `.stream.jsonl`;
  - `traces/.../events.jsonl` and `officeagent.log`;
  - `officejs/NN.js` (1076 files);
  - `bash/NN.sh`;
  - `sql.txt` (98 folders: on 49, onx 49, off 0, because off has no ctxcore);
  - `final.xlsx` (348 folders);
  - `MISSING`, where something could not be found.
- **Example:** [b2.off.r1/S1__CIH-07](https://dev.azure.com/ardincubation/Succinct/_git/askbench-eval?path=/cihc.debug/b2.off.r1/S1__CIH-07&version=GBmain).
- **Silent push failure:** cj02's shard ab685f28 (1214 files) was committed but never pushed. It lost a push race and nothing reported it, the same class as OA 53/R.7. cj07 pushed it as cab1cb7f and rebuilt the index from 120/349 to 349/349.
- **MISSING notes (9):**
  - 8 runs were found under a different rN folder than the ledger names (R1 mislabel): z272.onx.r3 x5 (S3-3508, soc-15-1241, soc-11-9072, soc-19-2041, S3-18618, found in r1/onx), plus b2 CIH-04 in off.r1, on.r1 and onx.r1 (found in r2).
  - b2.off.r2 soc-11-9072 has no aserver traces and no final.xlsx.
- **Duplicate path:** c13 55a4b125 also whitelisted `<iter>/shard.*/debug/`. c00 ruled cj04 the single owner, so that path is expected to stay empty. Room finding: 20261007T094840Z-457820.
