# Wave retro part A -- commit / line count, all repos, 2026-10-23 .. 10-30

Spec: fix.archive/wave-retro.spec.md@55e7e7bb part A.  Author: cj01_w3g1_orch.

## Method
- `git log --all --no-merges --since=2026-10-23 --author=bazhou@microsoft.com --numstat` per repo, after `git fetch --all`.
- Kind per file: askbench-eval = DATA (all run ledgers); EAEval report/ + data/ = DATA except *.md = DOCS;
  *.md/.org/.org.txt/.rst = DOCS; code ext (py ts js mjs sh ps1 cs go yml toml ...), Makefile, bin/* = CODE; rest DATA.
  A commit's kind = its dominant kind by lines changed.
- Wave = commit time vs cluster boundaries: w3 <= bf2995d7 (10-25 05:24Z), w4 <= 260f7aa6 (10-28 02:54Z),
  w5 <= 6cdda533 (10-29 02:40Z), w6 <= b5812876 (10-30 05:13Z), post = after.
- Not counted: other authors in OfficeAgent (augloopsvc bot bumps / "Tag Asserts") and CopilotDatasets (upstream);
  wwwrootsdx 0 commits; copilot-proxy external.  ssg-sim (ssg_agent/.github/skills), evnlocal (EAEval src/evnlocal,
  AL lib/evnlocal), AL-Server/al_wsl_build (augloop-workflows branch dki_research/al_wsl_build) are inside counted
  repos; W-/L-server are log corpora.

## Totals per repo (commits / +lines / -lines)
| repo              | commits  | files     | +lines       | -lines     | CODE c/+/-           | DATA c/+/-               | DOCS c/+/-           |
|-------------------|----------|-----------|--------------|------------|----------------------|--------------------------|----------------------|
| cluster           | 783      | 238       | +20147       | -2291      | 107/+7139/-643       | 62/+866/-295             | 614/+12142/-1353     |
| askbench-eval     | 3832     | 9989      | +968715      | -4103      | 0                    | 3832/+968715/-4103       | 0                    |
| EAEval_Codebase   | 279      | 836       | +141199      | -8381      | 74/+13939/-1194      | 58/+120158/-6677         | 147/+7102/-510       |
| bin2md            | 33       | 42        | +3147        | -140       | 4/+585/-11           | 7/+2151/-62              | 22/+411/-67          |
| ssg_agent         | 26       | 119       | +6191        | -271       | 22/+5541/-261        | 0/+350/-3                | 4/+300/-7            |
| OfficeAgent       | 36       | 35        | +3063        | -168       | 28/+2666/-79         | 0/+6                     | 8/+391/-89           |
| augloop-workflows | 10       | 17        | +2756        | -1090      | 10/+2753/-1090       | 0/+3                     | 0                    |
| lserver           | 4        | 4         | +1327        | -40        | 0                    | 0/+251                   | 4/+1076/-40          |
| CopilotDatasets   | 8        | 1225      | +339184      | -58673     | 0/+80                | 8/+334786/-58673         | 0/+4318              |
| wwwrootsdx        | 0        |           |              |            |                      |                          |                      |
| **ALL**           | **5011** | **12505** | **+1485729** | **-75157** | **245/+32703/-3278** | **3967/+1427286/-69813** | **799/+25740/-2066** |

Share: CODE 4.9% of commits, 2.2% of +lines; DATA 79% / 96%; DOCS 16% / 1.7%.
askbench-eval lines are mostly debug trajectories (af03.debug +770k, h30.debug +171k); an rbcb09 run dir is ~250-330 lines.

## Per wave
| wave | commits | +lines   | -lines | CODE c/+/-      | DATA c/+/-          | DOCS c/+/-      |
|------|---------|----------|--------|-----------------|---------------------|-----------------|
| w3   | 1302    | +1159701 | -56148 | 97/+13767/-660  | 889/+1138663/-54750 | 316/+7271/-738  |
| w4   | 997     | +288433  | -16322 | 93/+15108/-2332 | 708/+261276/-13221  | 196/+12049/-769 |
| w5   | 1807    | +20839   | -1696  | 40/+2859/-197   | 1611/+14737/-1247   | 156/+3243/-252  |
| w6   | 889     | +16127   | -911   | 13/+875/-88     | 759/+12509/-595     | 117/+2743/-228  |
| post | 16      | +629     | -80    | 2/+94/-1        | 0/+101              | 14/+434/-79     |

| repo commits      | w3  | w4  | w5   | w6  | post |
|-------------------|-----|-----|------|-----|------|
| cluster           | 378 | 168 | 129  | 98  | 10   |
| askbench-eval     | 843 | 652 | 1591 | 746 | 0    |
| EAEval_Codebase   | 26  | 153 | 60   | 35  | 5    |
| bin2md            | 26  | 6   | 0    | 1   | 0    |
| ssg_agent         | 8   | 2   | 14   | 2   | 0    |
| OfficeAgent       | 15  | 10  | 8    | 3   | 0    |
| augloop-workflows | 1   | 4   | 5    | 0   | 0    |
| lserver           | 0   | 0   | 0    | 3   | 1    |
| CopilotDatasets   | 5   | 2   | 0    | 1   | 0    |

| CODE +lines       | w3   | w4          | w5   | w6  |
|-------------------|------|-------------|------|-----|
| cluster           | 5123 | 1458        | 218  | 340 |
| EAEval            | 2762 | 9654        | 1296 | 133 |
| ssg_agent         | 3894 | 747         | 871  | 29  |
| OfficeAgent       | 1582 | 715         | 91   | 278 |
| augloop-workflows | 0    | 2361 (-945) | 383  | 0   |
| bin2md            | 317  | 173         | 0    | 95  |

CODE is front-loaded (w3+w4 = 190 of 245 CODE commits, +28.9k of +32.7k); bench DATA commits peak in w5 (1591).

## Score trajectory (RBCB 161, onx)
d1b 95 (assert 40 / ojs 29 / plan 26) -> w5 Z 113 (+0.112 CI [+.056,+.168]) -> w5 FINAL 125 (45/37/43, EAEval
c539c44f9c) -> w6 137 Z x3 129/130/126 (EAEval e834fce9eb).  Paired 146 vs cloud61 107.2: d1b ~85 -> w5 FINAL 111 ->
w6 114.3 (assert 40.3 vs 40.7 no; ojs 36 vs ~35.3 +.015 CI spans 0; plan +.114 CI [+.025,+.203]).

## Commits that moved a score (measured, cited)
| wave | plan         | commit(s)                                                                                                  | kind         | measured move                                                                                         |
|------|--------------|------------------------------------------------------------------------------------------------------------|--------------|-------------------------------------------------------------------------------------------------------|
| w3   | 124 G        | EAEval src/rule03.py (G.1) + gold fix (G.2), verified ec92c549                                             | GRADER       | af03 onx c3 37/41, c3r2 38/41 vs offp 34/41; grader moved af03 more than any ask delta                |
| w3   | 124 A/H      | prg ask-shape (A.1/A.2), OA answer/commits/apply readback (H.1/H.2)                                        | CODE         | part of the 124 G4 37-38/41 (A.3 ablation in fix.archive/124.af03.grader.ask.ctxcore.md)              |
| w4/5 | 131          | AL d4de637 (OfficeJSEvaluator keeps cause), AL eef287f (dashStyle polyfill), EAEval 7e25e2355b             | GRADER/INFRA | sv502 false FAIL -> PASS; ERR-lost 0; ids34/rwt7/ms115 ERR -> graded                                  |
| w5   | 133          | wserver connect / ERROR-not-FAIL driver                                                                    | INFRA        | cc44, cc55, ids34 ERROR -> PASS (3 of the w5 Z ojs +7)                                                |
| w5   | 132          | EAEval 2b7c5b165b / 629b58df88 (universal grader + rbcb_suite --check), sel fix a88be46178                 | GRADER/INFRA | 9 "no grader" cases graded; analyze-data_107 + _415 back to PASS 2/2                                  |
| w5   | 134 B        | EAEval e9aea1e733 (stage grounding), OA ctxcore SKILL 9ac85a49720 8a98f34dc72 d445b4c5cb2                  | CODE         | smoke 6/8; assert 44/49 vs 40 (+0.082 CI [-.020,+.184] -- not beyond noise alone)                     |
| w5   | 135 Bsmoke   | EAEval c3c8d54959                                                                                          | CODE         | bc13 cc61 cc78 cc79 flipped (4/7); ojs Z 36/45 vs 29 +.156 CI [+.067,+.267]                           |
| w5   | 136 B2       | ssg 4cc2950+064eb8d (WORKBOOK_SPEC), f637ccc+45561a9 (SOURCE_GROUNDING), e60db9e+61defb0 (charts), 891ad71 | CODE         | 5/13 flipped 2/2 (ad359 mb10 bcf34 attributable); plan C2 45,41/67 vs 26 = +.28/+.22 > .10 judge band |
| w6   | 132 W6B / Y1 | b2m 5e00446 (stacked header blocks -> own tables), OA f9d40b6cc45 (no #DIV/0! copy)                        | CODE         | hs46 3/3, office-bench_1 3/3 PASS in 137 Z                                                            |
| w6   | 134 E1       | ob1 grounding, EAEval 96d9c467b7                                                                           | INFRA        | ob1 2/2                                                                                               |
| w6   | 135 H        | OA b7ffde029ce                                                                                             | CODE         | cc28 2/2, ms115 1/2                                                                                   |
| w6   | 137 Z        | integrate EAEval e834fce9eb                                                                                | --           | plan +.114 beyond noise; assert/ojs inside noise                                                      |

## Commits that did not move a score
- 135 B cluster 00208b11 + OA 775e10d272a: 0/4 (smoke not run); 135 B2 cluster f850b198 (3 prg-ask write rules): 0/3;
  135 B4 EAEval c9cb8d148: 0/3 (cc5, sv502 out of reach); 135 H.3: inert, dropped.
- 136 B ssg f2768bd (chat_log to judge): 2/17; 136 C r1/r2 28/67 vs 26 = noise; bc1, cc25 flips = variance.
- 136 H2: NOGO -- h105 plan gap is inside the .10 flip band (09.3 B: plan flip .10, kappa .91).
- 125 G1 missed (hc3b 18/44, needed 19); 126 G0/G4 not met (hc3b gap 5 grader / 2 impl); 134 W6 assert 40.33 vs 40.7 NOT MET.

## Reading
- 245 CODE commits (+32.7k) carried every measured move; the other 4766 commits are run ledgers and plan/room docs.
- Grader/infra fixes (124 G, 131, 132, 133) moved as many verdicts as agent fixes, and earlier: fix the meter first.
- Agent movers were few and specific: grounding staging (134), ctxcore SKILL rules (134/135), ssg spec+grounding (136 B2).
- Many smoke-targeted fixes flipped 0/N; generic prompt rules (135 B2) and judge-input changes (136 B) did not move.
