# dshc week: commits in all repos, 2026-11-09 (Mon) .. 2026-11-13 (Fri)

Companion to dshc.cost.md.  Measured 2026-11-14 ~14:20Z on CPC-bazho-03PFZ (c07):
`git log --all --no-merges --since=2026-11-09T00:00:00Z --until=2026-11-14T00:00:00Z` per repo under /workspace,
dates UTC.  "Ours" = author Bartuer Zhou / bazhou; OfficeAgent and automode also carry other people's commits.
No wserver git repo exists on the box (W-Server / L-server / AL-Server are deploy dirs): the wserver pane lives in
wwwrootsdx, the wserver harness in ssg_agent (ssg-sim), L-server in lserver, the AL grader in augloop-workflows.

## By day x repo (ours)

| Repo              | Role this week                                          | 11-09 Mon | 11-10 Tue | 11-11 Wed | 11-12 Thu | 11-13 Fri | Ours      | All authors |
|-------------------|---------------------------------------------------------|-----------|-----------|-----------|-----------|-----------|-----------|-------------|
| askbench-eval     | per-case bench results (`271 pair ...`)                 | 44        | 4         | 914       | 3,077     | 1,552     | **5,591** | 5,591       |
| cluster           | plans, launchers, fleet rolls, bundles                  | 37        | 79        | 91        | 162       | 41        | **410**   | 410         |
| OfficeAgent       | 58 DSF merge, 59 reasoning, xlsx_js FG, 57 switch       | 18        | 38        | 11        | 6         | 0         | **73**    | 697         |
| automode          | 01 model switch (Mon), 02.dshc master plan, 03 baseline | 30        | 24        | 3         | 0         | 0         | **57**    | 64          |
| workspace         | lserver gitlink/bundles, 160 playbooks, 165 install     | 13        | 22        | 4         | 6         | 0         | **45**    | 45          |
| lserver           | plan 20 mai GHE route, plan 21 DeepSeek-V4.1-Flash      | 3         | 19        | 1         | 0         | 0         | **23**    | 23          |
| bin2md            | plan 19 EDGAR tables (160 precondition)                 | 0         | 14        | 5         | 3         | 0         | **22**    | 22          |
| augloop-workflows | AL grader: 05 pin, 06 local vLLM regrade                | 0         | 10        | 4         | 0         | 0         | **14**    | 14          |
| chathook          | Teams relay                                             | 5         | 7         | 0         | 0         | 1         | **13**    | 13          |
| ssg_agent         | wserver harness: omni/dsf/mai/luna lanes, arm flights   | 0         | 1         | 7         | 5         | 0         | **13**    | 13          |
| wwwrootsdx        | wserver pane: plan 14 omni client/invoke, 58 D.6 relay  | 1         | 9         | 2         | 0         | 0         | **12**    | 12          |
| EAEval_Codebase   | dshc_suite: Chi DSFEval 192 cases                       | 0         | 0         | 1         | 0         | 0         | **1**     | 1           |
| **Total**         |                                                         | **151**   | **227**   | **1,043** | **3,259** | **1,594** | **6,274** | 6,905       |

Without askbench-eval's result commits (code + plans only): 11-09 107, 11-10 223, 11-11 129, 11-12 182, 11-13 42 =
**683**.

## By day: what landed

**11-09 Mon** -- automode plan 01: mai -> luna/astra model switch on rbcb09; mai served via GHE
- automode 01 A-E: mai 2/5, mai2luna 3/5, mai2astra 5/5
- lserver 6e61f9a: mai GHE-only route
- wwwrootsdx 4e78431: omni client/invoke HOLD plan

**11-10 Tue** -- ds onboarding
- lserver ca4bd01 DSF Substrate row, 57dc989 reasoning on all paths, f2afd66 `</think>` close
- OfficeAgent 30e459b7c1..73346a1ec4: plan 58 merge of Chi's dsf-substrate c227815c9c; 2cbc811880 plan 59 DSF reasoning
- wwwrootsdx 57c6a1d omni client/invoke; a7dea4c pane relays openai_request to L-server
- ssg_agent 058abd0: WSERVER_AGENT=omni
- cluster 890c500a: lserver bundle
- automode e4ebe58 02.dshc master plan; a77ac20 plan 03 baseline

**11-11 Wed** -- dshc climb starts; vLLM grader fix
- lserver d55df6f ds fix (cluster 3eefb915 re-pin, 59da9384 fleet roll)
- cluster 161 ds.sync, 162 dshc.climb
- cluster vllm-regrade.py 9d97437a / d8602d79 / e560cf60; 60c6bf12 blank-screenshot RCA
- augloop-workflows plan 06: local == cloud regrade 93%
- OfficeAgent xlsx_js FG v3-v6; de58949130 local VLLM grading
- EAEval_Codebase 2bf5bcdf417: dshc_suite 192 cases

**11-12 Thu** -- peak: 163/164/165/166/167/169 in parallel
- 3,077 askbench result commits
- OfficeAgent xlsx_js FG D3/D4/D10/D12
- 167 luna / DSF / MAI 3-way compare
- 169 dshc192 D12 launch; dc1ea33e vLLM-off decision

**11-13 Fri** -- finals
- 167 R: gpt-6.1-sol no-regress (D12 69.8% vs stock 68.5%)
- 169 ctl/sol fills, Teams draft

## cluster by plan (week)

| Plan                                         | Title                                                  | 11-09  | 11-10  | 11-11  | 11-12   | 11-13  | Total   |
|----------------------------------------------|--------------------------------------------------------|--------|--------|--------|---------|--------|---------|
| 58                                           | service.repair (fleet rolls incl. lserver DSF bundles) | 8      | 24     | 31     | 6       | 2      | 71      |
| 160                                          | search.scenario.mining (model pin, demo pipeline)      | 0      | 39     | 7      | 4       | 0      | 50      |
| 161                                          | ds.sync                                                | 0      | 0      | 24     | 0       | 0      | 24      |
| 162                                          | dshc.climb                                             | 0      | 0      | 20     | 4       | 0      | 24      |
| 163                                          | dsh.ojs.dsf                                            | 0      | 0      | 0      | 22      | 0      | 22      |
| 164                                          | rca                                                    | 0      | 0      | 0      | 6       | 0      | 6       |
| 165                                          | fix.CLI.annoy.byok.128k (bench infra)                  | 0      | 0      | 0      | 17      | 0      | 17      |
| 166                                          | wave.for.ojs                                           | 0      | 0      | 0      | 21      | 0      | 21      |
| 167                                          | kvcache.dsf                                            | 0      | 0      | 0      | 40      | 9      | 49      |
| 168                                          | bench.ready.sustain (bench infra)                      | 0      | 0      | 0      | 2       | 0      | 2       |
| 169                                          | dsf.fullset.hill.climb                                 | 0      | 0      | 0      | 18      | 27     | 45      |
| 157/158/159/156                              | prg facts / pipeline audit / Windows node              | 15     | 0      | 0      | 0       | 0      | 15      |
| vllm-regrade + lserver bundles + fix.archive | (unnumbered)                                           | 0      | 3      | 4      | 2       | 0      | 9       |
| other                                        | status, misc plans (153, 106, 92, ...)                 | 14     | 13     | 5      | 14      | 3      | 49      |
| **Total**                                    |                                                        | **37** | **79** | **91** | **162** | **41** | **410** |

## Other repos by plan (week, ours)

Every repo keeps its own plans in `<repo>/.github/REPL/NN.*.org.txt`.  Plan = the subject's leading number; commits
without one are assigned by subject (e.g. `xlsx_js FG ...` -> OA 59, `pdf 17 ...` -> bin2md 17).  A row in
parentheses is work done in this repo for ANOTHER repo's plan (bundle/gitlink rolls, harness support).
wwwrootsdx is the wserver repo; the AL grader repo is augloop-workflows.

### OfficeAgent

| Plan                      | Title                     | 11-09  | 11-10  | 11-11  | 11-12 | 11-13 | Total  |
|---------------------------|---------------------------|--------|--------|--------|-------|-------|--------|
| 59                        | dshc.hill.climb           | 0      | 12     | 10     | 5     | 0     | 27     |
| 58                        | merge.chiz.dsf            | 0      | 25     | 1      | 0     | 0     | 26     |
| 57                        | graduation.switch.at.tool | 17     | 1      | 0      | 0     | 0     | 18     |
| (bin2md 15 in OA ctxcore) |                           | 0      | 0      | 0      | 1     | 0     | 1      |
| (status / misc)           |                           | 1      | 0      | 0      | 0     | 0     | 1      |
| **Total**                 |                           | **18** | **38** | **11** | **6** | **0** | **73** |

### automode

| Plan            | Title          | 11-09  | 11-10  | 11-11 | 11-12 | 11-13 | Total  |
|-----------------|----------------|--------|--------|-------|-------|-------|--------|
| 01              | run.local.eval | 28     | 15     | 0     | 0     | 0     | 43     |
| 02              | dshc           | 0      | 5      | 2     | 0     | 0     | 7      |
| 03              | dshc.baseline  | 0      | 3      | 0     | 0     | 0     | 3      |
| (status / misc) |                | 2      | 1      | 1     | 0     | 0     | 4      |
| **Total**       |                | **30** | **24** | **3** | **0** | **0** | **57** |

### workspace

| Plan                 | Title                                                                   | 11-09  | 11-10  | 11-11 | 11-12 | 11-13 | Total  |
|----------------------|-------------------------------------------------------------------------|--------|--------|-------|-------|-------|--------|
| 26                   | windows.node.program.files + yolo.root.exp.on.cj01 (two files share 26) | 2      | 13     | 0     | 0     | 0     | 15     |
| 23                   | field.receive.call.from.chathook.and.rely.to.ask                        | 1      | 0      | 0     | 5     | 0     | 6      |
| 25                   | case.takeaway.bundle                                                    | 6      | 0      | 0     | 0     | 0     | 6      |
| (lserver 21 bundle)  |                                                                         | 0      | 6      | 0     | 1     | 0     | 7      |
| (cluster 160)        |                                                                         | 3      | 0      | 4     | 0     | 0     | 7      |
| (wserver 14 bundle)  |                                                                         | 0      | 2      | 0     | 0     | 0     | 2      |
| (chathook 08 bundle) |                                                                         | 0      | 1      | 0     | 0     | 0     | 1      |
| (status / misc)      |                                                                         | 1      | 0      | 0     | 0     | 0     | 1      |
| **Total**            |                                                                         | **13** | **22** | **4** | **6** | **0** | **45** |

### lserver

| Plan               | Title                      | 11-09 | 11-10  | 11-11 | 11-12 | 11-13 | Total  |
|--------------------|----------------------------|-------|--------|-------|-------|-------|--------|
| 21                 | deepseek.support           | 0     | 17     | 1     | 0     | 0     | 18     |
| 20                 | mai.ghe.route              | 2     | 0      | 0     | 0     | 0     | 2      |
| 22.3               | 3.ghe.account              | 0     | 1      | 0     | 0     | 0     | 1      |
| 19                 | windows.node.program.files | 1     | 0      | 0     | 0     | 0     | 1      |
| (automode 01 CoGS) |                            | 0     | 1      | 0     | 0     | 0     | 1      |
| **Total**          |                            | **3** | **19** | **1** | **0** | **0** | **23** |

### bin2md

| Plan      | Title               | 11-09 | 11-10  | 11-11 | 11-12 | 11-13 | Total  |
|-----------|---------------------|-------|--------|-------|-------|-------|--------|
| 17        | pdf.table.rows      | 0     | 7      | 0     | 0     | 0     | 7      |
| 18        | iXBRL               | 0     | 7      | 0     | 0     | 0     | 7      |
| 19        | EDGAR               | 0     | 0      | 5     | 0     | 0     | 5      |
| 15        | wide.spec.query.fix | 0     | 0      | 0     | 2     | 0     | 2      |
| 106       |                     | 0     | 0      | 0     | 1     | 0     | 1      |
| **Total** |                     | **0** | **14** | **5** | **3** | **0** | **22** |

### augloop-workflows

| Plan            | Title                 | 11-09 | 11-10  | 11-11 | 11-12 | 11-13 | Total  |
|-----------------|-----------------------|-------|--------|-------|-------|-------|--------|
| 05              | grader.align.chiz.dsf | 0     | 10     | 0     | 0     | 0     | 10     |
| 06              | vllm.blank.screenshot | 0     | 0      | 2     | 0     | 0     | 2      |
| (status / misc) |                       | 0     | 0      | 2     | 0     | 0     | 2      |
| **Total**       |                       | **0** | **10** | **4** | **0** | **0** | **14** |

### chathook

| Plan            | Title                                         | 11-09 | 11-10 | 11-11 | 11-12 | 11-13 | Total  |
|-----------------|-----------------------------------------------|-------|-------|-------|-------|-------|--------|
| 07              | dogfood.workflow                              | 5     | 0     | 0     | 0     | 0     | 5      |
| 03              | beautify.teams.message                        | 0     | 4     | 0     | 0     | 0     | 4      |
| 08              | artifacts.sent.permission.set.to.all.attendee | 0     | 3     | 0     | 0     | 0     | 3      |
| (status / misc) |                                               | 0     | 0     | 0     | 0     | 1     | 1      |
| **Total**       |                                               | **5** | **7** | **0** | **0** | **1** | **13** |

### ssg_agent

| Plan                      | Title | 11-09 | 11-10 | 11-11 | 11-12 | 11-13 | Total  |
|---------------------------|-------|-------|-------|-------|-------|-------|--------|
| (cluster 162/167 harness) |       | 0     | 0     | 7     | 3     | 0     | 10     |
| (cluster 106/160 purl)    |       | 0     | 0     | 0     | 1     | 0     | 1      |
| (workspace 165)           |       | 0     | 0     | 0     | 1     | 0     | 1      |
| (OA 58 rbcb-DSF)          |       | 0     | 1     | 0     | 0     | 0     | 1      |
| **Total**                 |       | **0** | **1** | **7** | **5** | **0** | **13** |

### wwwrootsdx

| Plan            | Title              | 11-09 | 11-10 | 11-11 | 11-12 | 11-13 | Total  |
|-----------------|--------------------|-------|-------|-------|-------|-------|--------|
| 14              | omni.client.invoke | 1     | 8     | 0     | 0     | 0     | 9      |
| 58              |                    | 0     | 1     | 0     | 0     | 0     | 1      |
| (AL 06 support) |                    | 0     | 0     | 2     | 0     | 0     | 2      |
| **Total**       |                    | **1** | **9** | **2** | **0** | **0** | **12** |

### EAEval_Codebase

| Plan                     | Title | 11-09 | 11-10 | 11-11 | 11-12 | 11-13 | Total |
|--------------------------|-------|-------|-------|-------|-------|-------|-------|
| (cluster 162 dshc_suite) |       | 0     | 0     | 1     | 0     | 0     | 1     |
| **Total**                |       | **0** | **0** | **1** | **0** | **0** | **1** |

## Notes

- askbench-eval 5,591 = 5,535 dshc result commits (11-11..13) + 48 sw01/rbcb09 (automode 01, mostly 11-09) + 8 other.
- OfficeAgent all-authors 697 = 73 ours + 624 other teams' PRs merged into the same branches (not dshc work).
- automode all-authors 64 = 57 ours + 7 Justin Ding.
- cluster plan numbers are parsed from the subject prefix (`NNN ...`, `plan NNN`, `+NNN`); unnumbered cluster
  commits are in "other" / the vllm-regrade row.  Per-repo plan tables sum to the per-repo "Ours" column (273).
- History: first version (c5257a43 / 81b4cc51) covered 11-11..11-13 with a narrower dshc filter; widened to the whole
  week and all repos 14:20Z (user: include 11-09/11-10 ds onboarding and Monday's automode work).
