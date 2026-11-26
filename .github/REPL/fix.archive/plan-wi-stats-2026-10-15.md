# Plan + WI stats across the 9 manifest repos -- 2026-10-15

Snapshot taken on c00 at 2026-10-15T09:55Z from local checkouts. The repo list is
`archive/bench-manifest.json .repos`; dot-emacs is marked optional there.
A plan is a `.github/REPL/*.org.txt` file. A WI is a `- [ ]`, `- [X]` or `- [-]` line.

## 1. Plans per repo

| repo (path)                                  | commits | plans ever | plans now |   WIs now | WIs done |  done % |
|----------------------------------------------|--------:|-----------:|----------:|----------:|---------:|--------:|
| OfficeAgent (`OfficeAgent`)                  |   13927 |         68 |        67 |      4724 |     3164 |     66% |
| cluster (`cluster`)                          |    3256 |        113 |       108 |      2824 |     2093 |     74% |
| ssg_agent (`ssg_agent`)                      |     950 |         39 |        38 |      1409 |      979 |     69% |
| lserver (`lserver`)                          |     124 |         22 |        21 |       579 |      495 |     85% |
| bin2md (`bin2md`)                            |     638 |         10 |         9 |       436 |      380 |     87% |
| wwwrootsdx (`wwwrootsdx`)                    |     248 |         11 |        10 |       236 |      213 |     90% |
| dot-emacs (`dot-emacs`)                      |    1797 |         12 |        11 |       201 |      191 |     95% |
| excel-cihc-grader (`augloop-workflows`)      |      37 |          4 |         4 |        77 |       56 |     72% |
| askbench-eval (`askbench-eval`)              |    3972 |          0 |         0 |         - |        - |       - |
| CopilotDatasets (`datasets/CopilotDatasets`) |      12 |          0 |         0 |         - |        - |       - |
| **total**                                    |         |    **279** |   **268** | **10486** | **7571** | **72%** |

## 2. Plans and WIs per week (all repos, ISO week of the commit)

`WIs added` is checkbox lines added minus removed. `WIs done` is the net change in `[X]` lines,
so it can be larger than `WIs added` in the same week (W18, W36).

| week     | new plans | WIs added | WIs done | plans so far | WIs so far |
|----------|----------:|----------:|---------:|-------------:|-----------:|
| 2026-W10 |         3 |       153 |      153 |            3 |        153 |
| 2026-W12 |         2 |       117 |      117 |            5 |        270 |
| 2026-W13 |         2 |        22 |       11 |            7 |        292 |
| 2026-W14 |         1 |        15 |       15 |            8 |        307 |
| 2026-W15 |         4 |       184 |       22 |           12 |        491 |
| 2026-W16 |         5 |       659 |      146 |           17 |       1150 |
| 2026-W17 |        10 |       920 |      584 |           27 |       2070 |
| 2026-W18 |         1 |       154 |      546 |           28 |       2224 |
| 2026-W19 |         1 |        64 |       25 |           29 |       2288 |
| 2026-W20 |         3 |       296 |      101 |           32 |       2584 |
| 2026-W21 |         1 |       138 |      128 |           33 |       2722 |
| 2026-W22 |         3 |       205 |       87 |           36 |       2927 |
| 2026-W23 |         2 |       159 |      139 |           38 |       3086 |
| 2026-W24 |         0 |        90 |       49 |           38 |       3176 |
| 2026-W25 |         1 |       137 |       62 |           39 |       3313 |
| 2026-W26 |         1 |        62 |       14 |           40 |       3375 |
| 2026-W27 |         1 |       146 |       63 |           41 |       3521 |
| 2026-W28 |         1 |       130 |       14 |           42 |       3651 |
| 2026-W29 |         1 |       142 |      125 |           43 |       3793 |
| 2026-W30 |         2 |       144 |       93 |           45 |       3937 |
| 2026-W31 |         6 |       252 |      204 |           51 |       4189 |
| 2026-W32 |        11 |       375 |      298 |           62 |       4564 |
| 2026-W33 |        20 |       803 |      691 |           82 |       5367 |
| 2026-W34 |         9 |       359 |      165 |           91 |       5726 |
| 2026-W35 |        13 |       460 |      323 |          104 |       6186 |
| 2026-W36 |         5 |       272 |      277 |          109 |       6458 |
| 2026-W37 |        16 |       429 |      284 |          125 |       6887 |
| 2026-W38 |        23 |       478 |      387 |          148 |       7365 |
| 2026-W39 |        45 |       841 |      636 |          193 |       8206 |
| 2026-W40 |        51 |      1109 |      962 |          244 |       9315 |
| 2026-W41 |        24 |       721 |      545 |          268 |      10036 |
| 2026-W42 |        11 |       526 |      417 |          279 |      10562 |

W42 is partial, up to 2026-10-15.

## 3. New plans per repo, last 8 weeks

| repo              | W35 | W36 | W37 | W38 | W39 | W40 | W41 | W42 |
|-------------------|----:|----:|----:|----:|----:|----:|----:|----:|
| excel-cihc-grader |   0 |   0 |   0 |   0 |   0 |   3 |   1 |   0 |
| dot-emacs         |   0 |   0 |   0 |   1 |   1 |   5 |   0 |   0 |
| lserver           |   0 |   0 |   4 |   0 |   1 |   0 |   0 |   2 |
| cluster           |   0 |   0 |   4 |  18 |  37 |  32 |  15 |   7 |
| wwwrootsdx        |   0 |   0 |   7 |   2 |   0 |   0 |   0 |   2 |
| OfficeAgent       |   1 |   0 |   1 |   1 |   6 |   3 |   5 |   0 |
| bin2md            |   5 |   2 |   0 |   1 |   0 |   2 |   0 |   0 |
| ssg_agent         |   7 |   3 |   0 |   0 |   0 |   6 |   3 |   0 |

## Reading
- Through W30 the repos added about 2 plans a week. That rose to 45 in W39 and 51 in W40, mostly in cluster (37 and 32).
- W40 was the busiest week for WIs: 1,109 added and 962 done.
- OfficeAgent has about 45% of the current WIs (4,724) and the lowest done rate (67%).
- askbench-eval and CopilotDatasets have no plans; they hold data only.
- excel-cihc-grader plans live in `augloop-workflows`, branch `dki_research/al_wsl_build`.

## Method (reproduce; LC_ALL=C)
```bash
# first-add week per plan file
git log --diff-filter=A --name-only --format='§WK%ad' --date=format:%G-W%V -- '.github/REPL/*.org.txt' '.github/REPL/**/*.org.txt'
# weekly WI deltas: count +/- '- [ ]' and '- [X]' lines in the -p output
git log -p --no-renames --format='§WK%ad' --date=format:%G-W%V -- '.github/REPL/*.org.txt' '.github/REPL/**/*.org.txt'
# WIs now
grep -cE '^\s*- \[[ xX-]\]' FILE ; grep -cE '^\s*- \[[xX]\]' FILE
```
Caveats:
- A rename counts as a new plan, because files are keyed by basename.
- The net history total (10,562) differs from the WIs now in the current files (10,486) because of deleted plans and checkbox lines in other forms.
- Boxes with commits not yet pulled to c00 are not included.
