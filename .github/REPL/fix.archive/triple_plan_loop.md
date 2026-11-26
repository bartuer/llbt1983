# triple_plan_loop — 90 / 273 / 55 run as one monitored loop (2026-10-10..11)

One ORCH session (c05_67_idle) ran three plans concurrently from a single
monitor schedule (40 ticks, 10-10 10:08Z .. 10-11 01:28Z):

| plan                         | repo        | room    | goal | closed by    |
|------------------------------|-------------|---------|------|--------------|
| 90 ask per-step schema       | cluster     | topic   | 5/5  | `6d42977`    |
| 273 ssg debug skill          | ssg_agent   | commits | 5/5  | `04e7d87`    |
| 55 ctxcore formula ssg style | OfficeAgent | dev     | 4/4  | `5ae6973c72` |

## Bench results and the code each result ran on

| result                                       | prg (cluster)               | ssg_agent | OA           | latest for all repos?                                                             |
|----------------------------------------------|-----------------------------|-----------|--------------|-----------------------------------------------------------------------------------|
| 90 E.3 full.s90.r2 2997/3101 = 96.6%         | `7d1b1f4` (grade `b28cb32`) | n/a       | n/a          | yes for cluster (`7d1b1f4` = last prg/askbench code commit); ssg/OA not exercised |
| 55 p55z3 r1/r2 26/28 x2 (formula misses 1/0) | `651222a`                   | `6d5cd67` | `e604468fdf` | no: lacks prg `7d1b1f4` (E.2 query-step wave)                                     |
| 273 z9k7 r1/r2 26/28 x2                      | `6313662` / `f287dfa`       | `9886afd` | `b4230e950c` | no: lacks OA C.5 `e604468fdf` and prg `7d1b1f4`                                   |

Latest code stack = prg `7d1b1f4` + ssg_agent `6d5cd67` + OA `e604468fdf`
(later commits up to cluster `6d42977`, ssg `04e7d87`, OA `5ae6973c72` are
docs/ORCH only).  Before this doc no h4.28 run had used that combination.
That combined run is **h4.t3l** (below), the fair three-way bench that waited
for all three plans to finish.

## Commits and code change, 10-10 10:00Z .. 10-11 02:00Z (`git log --all --no-merges`)

"code" = lines outside `.github/REPL/`, `fix.archive/`, `*.md`, `*.org*`.
plan/other split by commit-subject regex (plan id / prg-ask / formula work);
87 B.fix counted under 90 (90 depended on it).

| repo        | 3-plan commits | lines            | code lines       | other commits                            |
|-------------|----------------|------------------|------------------|------------------------------------------|
| cluster     | 30             | +444 / −67       | +130 / −34       | 29 (+853 / −41; 91 room gate, 58 repair) |
| ssg_agent   | 33             | +3611 / −90      | +2495 / −67      | 0                                        |
| OfficeAgent | 16             | +888 / −61       | +152 / −28       | 17 (+12341 / −3086; other teams' PRs)    |
| **total**   | **79**         | **+4943 / −218** | **+2777 / −129** |                                          |

## Lessons

- Shared h4 lanes: 273 z9k7 and 55 p55z3 queued on the ssg lane lock
  (`f0126a5`) rather than preempting each other; this queueing worked.
- A per-plan 26/28 is not a combined result: each plan benched its own head
  against the other repos' older heads.  The fair comparison is one run
  at the latest code of all three repos.
- Bench regressions (h4.z97 drop starting at h4.273.onx.r1) were found with ssg debug
  (`ssg-debug.sh verdicts/rca`) rather than by rerunning.

## Combined e2e: h4.t3l (triggered 2026-10-11)

h4 onx x2, set h4.28, tag `t3l`, at prg >= `7d1b1f4`, ssg_agent >= `04e7d87`,
OA >= `5ae6973c72`.  Result row:

| run           | pass    | formula misses | notes |
|---------------|---------|----------------|-------|
| h4.t3l.onx.r1 | 20/28 (20/22 graded) | 0/3 (con65 4/4, fin170 4/4, sc123 6/6) | 6 ERROR = INFRA, not code: wwwrootsdx service crash 02:35Z (RCA below); content FAIL S3-21830 (recall 0), finbench-169 (recall 0) |
| h4.t3l.onx.r2 | **26/28** | 0/3 (con65 4/4, fin170 4/4, sc123 6/6) | 0 ERROR; FAIL soc-43-6014 (S1, 10 calls), finbench-169 (recall 0.611) |

Verdict (c02, run dir `/workspace/ssg-sim/pair_t3l_2026-10-11T021720Z`, r1+r2 meta: prg `8daf49a`
(>= 7d1b1f4), ssg `04e7d87`, oa `5ae6973c72`, al/grade `83cc15459`, www `54f9fd2`):
r2 **26/28 = z9k7 26/28 x2 = p55z3 26/28 x2**, so there is **no regression** from the three plans combined. r1's
20/28 is 6 infra ERROR (graded 20/22). Formula-regex misses are 0 on both runs (p55z3: 1/0). finbench-169 is the
known seldom-success case (h4_28_case_stats). h4formula_mine TOTAL: legs=51 fbp=8 hand=8 find=7 used=7
(SUMIFS 6, SUM 3, IFERROR 3, IF 3, ...). No first bad sha to name: the drop is infra only (wwwrootsdx fix `1697f4e`).


### RCA: h4.t3l.onx.r1 drop, 6 ERROR (/ssg debug, 2026-10-11 03:45Z)

- `ssg-debug.sh signals h4.t3l.onx.r1`: all 6 ERRORs are 0 calls with no answer. Graded content is 20/22,
  so these 6 never reached the model. Not a content regression in prg `8daf49a`, ssg `04e7d87` or OA `5ae6973c72`.
- Ledger: soc-13-1023 failed with `execute_script: session ssgd89affbb has no connected pane`. The next 5
  (soc-17-2061, soc-19-4031, soc-25-4031, S3-18618, S3-19573, 02:35:43..02:36:38Z) failed with
  `start_session: adapter EOF rc=1 ... service.absent`.
- c02 `~bazhou/.local/state/wwwrootsdx/logs/service.log`: `pane.disconnected ssgd89affbb` at 02:35:30Z, then the
  node process died: `Error: session ssgd89affbb failed: closed at SessionRegistry.failSession`, reached
  through `SessionManager.close`. This was an **unhandled promise rejection**. The next `listen.ready` came at 02:36:55Z.
- Root cause (wwwrootsdx `service/src/windows-helper/session-manager.ts` `execute`): the waiter `pending` is
  created before `sendToPane`. When the send throws because the pane is gone, `pending` is never awaited.
  The later `close()` rejects it, so the rejection is unhandled and Node 24 exits.
  One dropped pane therefore killed the service for every lane.
  Containers were not involved (restarts=0, no OOM).
- Fix: wwwrootsdx `1697f4e` (dki_research/adapter_trajectory) adds `pending.catch(() => undefined)`. It also
  adds a regression test, red without the fix and green with it. Full service suite 409/409.
  Not hot-deployed on c02 mid-r2 so r2 keeps www `54f9fd2` provenance; roll it after t3l.
- Re-run the 6 ERROR cases (or a fresh r3) after the roll to get the true r1 figure. Graded-only r1 is 20/22,
  in line with p55z3 26/28.


## h4.28 per-case stability

See [h4_28_case_stats.md](h4_28_case_stats.md). It covers all 60 h4.28 onx iters with ERROR excluded: 1 always success, 24 random flaky and 3 seldom success (p54 finbench-170, consulting-65, finbench-169).
