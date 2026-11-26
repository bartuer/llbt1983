# Wave retro spec (user 2026-10-30T07:24Z) -- input for the postmortem.md refresh

Window: wave room opened 2026-10-24T06:55Z (cj01_w3g1_orch join); use --since=2026-10-23 for
git so the w3 setup day is included. Goal = the hill climb (wave 3..6: beat cloud 6.1 on
assert / office.js / plan; plan 137 = Goal 2/3, assert missed).

## User asks (summarised)
1. Count commits and code change across ALL repos used to achieve the hill-climb goal.
2. Update .github/REPL/postmortem.md following .github/REPL/postmortem (the refresh rules:
   big picture first, a map not a changelog, ~81a0afe length, /frontier + /kiss lens).
   FOCUS: the cluster as a self-improving machine -- it climbs well when the bench and the
   grader are well chosen; we spent too much effort navigating a forest of benches/graders
   (h105, rbcb/RB/CB, c125/c126, hero, finbench, af/cd ...) and even a grader-learning repo
   (/workspace/datasets/EAEval_Codebase, plan 07 learn.from.EVN.local.grader).
3. This is retrospect + audit + review for the NEXT wave's strike: what to keep, what to cut.

## Preliminary count (c00_wave, author=bazhou, all branches, --no-merges, since 10-23)
| repo | commits | files | +lines | -lines | note |
|---|---|---|---|---|---|
| askbench-eval | 3832 | 16303 | +968715 | -4103 | mostly bench outputs/finals, not code -- split code vs data |
| cluster | 783 | 1086 | +20109 | -2285 | plans, bin/, skills |
| EAEval_Codebase | 279 | 1511 | +141200 | -8380 | grader + report/ data |
| bin2md | 33 | 72 | +3148 | -139 | |
| ssg_agent | 28 | 177 | +6237 | -271 | |
| OfficeAgent | 36 (+140 augloopsvc?) | 72 | +3063 | -168 | check which author ids are fleet sessions |
| augloop-workflows | 10 | 30 | +2756 | -1090 | |
| lserver | 4 | 10 | +1327 | -40 | |
| wwwrootsdx | 0 | | | | check other author ids / msradki remote |
| workspace (standalone installer, MSRADKI/Excel/_git/workspace, clone c17:/workspace/workspace) | 51 | 336 | +5961 | -633 | plans 01-09: provision, wserver fix, al+kiss, h20 bundle, 05 standalone install, follow upstream x2, 08 install e2e helix, 09 hero5 bundle |
NOT yet counted: AL-Server (al_wsl_build), ssg-sim, W-server, evnlocal, CopilotDatasets.
Separate CODE (src/bin/skills, *.py/*.ts/*.sh/*.js) from DATA (finals, reports, tsv/json) and DOCS (.org.txt, .md).

## Split
- A (count+audit): exact table above, all repos, all author ids used by fleet sessions, code/data/docs
  split, per-wave (w3,w4,w5,w6) breakdown; commits that actually moved a bench score (cite plan +
  bench delta) vs commits that did not. Write fix.archive/wave-retro.count.md.
- B (bench/grader forest audit): list every bench and grader used in waves 3-6, what decision each
  one drove, which were redundant/noisy (09.3 W6B noise band, 07 grader-learning, EVN-local vs
  cloud), measured grader agreement. Recommend the ONE bench + ONE grader set for the next wave.
  Write fix.archive/wave-retro.bench-grader.md.
- D (workspace installer audit, user 07:3xZ "not forget the work in workspace repo to build the
  standalone installer"): on c17 /workspace/workspace, read .github/REPL/01-09 + git log since 10-23.
  What the standalone installer now does end to end (helix e2e = plan 08), what it bundles (OA/AL/
  wserver/bin2md/hero5), how it follows cluster upstream, open gaps, and what the next wave must ship
  through it.  Write fix.archive/wave-retro.installer.md (cluster), push, post progress --wi retro/D.
- C (integrate, after A+B+D): refresh postmortem.md per the postmortem rules with the focus above.
  Replace superseded lessons, do not grow prose. Push. Post progress in room wave.
