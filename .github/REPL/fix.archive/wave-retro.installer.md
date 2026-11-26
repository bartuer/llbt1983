# Wave retro, part D: the workspace standalone installer

Spec: wave-retro.spec.md, part D. Author: cj01_w3g1_orch (moved from c17 on 10-30, because c17 is on live bootstrap support).

Source: the workspace repo (MSRADKI/Excel/_git/workspace) at master cd5c47a (10-30 07:43Z).

## 0. Count since 10-23

| metric | value |
|---|---|
| commits | 53 (49 Bartuer Zhou, 1 cj10_w3g9_orch c4a88b7, 3 ws-install-report bot) |
| files / lines | 338 files touched, +5985 / -639 (the spec row says 51 / 336 / +5961/-633; the difference is the 10-30 commits) |
| CODE / DATA / DOCS | +692 / +4213 / +1066 added lines |

CODE means sh, ps1, py, and bin/. DATA means install reports, PIN files, and LFS pointers. DOCS means org and md files.

Most of the lines are evidence and pins. The installer logic itself changed by about 700 lines.

## 1. What it does, end to end

1. **Entry.** `irm tinyurl.com/ws-bootstrap | iex` runs bootstrap.ps1. A dry run is `$env:WS_DRY=1`.
   - bootstrap.ps1 installs WSL, Ubuntu-26.04, and Git/GCM, clones to /workspace, then runs `./install.sh`.
   - install.ps1 does the Windows side: WV2, PIN, SHIM, WEF, ASR, SSH, DOCKER, VMBOOT.
2. **Stages in install.sh.** Each stage prints `STAGE=n name OK|FAIL why`. The return code is the first failing stage + 1. Every stage is idempotent and resumable.

   | n | stage | proves |
   |---|---|---|
   | 0 | preflight | WSL, docker, lfs, node 24, disk |
   | 1 | archive | each bundle's parts are present and their sha256 matches PROVENANCE |
   | 2 | container | officeagent-dev is up |
   | 3 | ssh | |
   | 4 | skills | ssg_agent skills + prg |
   | 5 | lserver | :11434 |
   | 6 | tserver | :11435 and /token/ado |
   | 7 | wserver | :47390, wwwrootsdx-mcp is HEALTHY |
   | 8 | alserver | :11040; the full built augloop-workflows tree |
   | 9 | aserver | the OA image (base label = archive/OA_IMAGE.PIN) serves :6010; this is an mcr base pull plus a docker load of the layer bundle, with no OA build |
   | 10 | bench | `bench-ctxcore.sh --fix/--check` |

3. **After the stages.**
   - SMOKE: `bin/smoke-addup.sh` runs an Excel add-up through wserver.
   - REPORT: `bin/install-report.sh` collects, redacts, commits, and pushes the evidence. It sets MODE=DRYRUN|REAL and detects STALE evidence. An all-OK install pushes a short OK.txt with its pins.
   - `bin/bench-ready.sh` checks rows L2..L6 and prints `READY yes`.
4. **Helix e2e (plan 08, DONE [2/2]).** The cloud PC CPC-bazho-HBMZA installed OK at 4265e4f.
   - SMOKE: Numbers!A11=55 in 21s.
   - Pins: OA 57ff24f, AL 2be1af27.
   - Then `ssg bench` dispatched to bench-ctxcore.
5. **Container e2e at plan 09 close (5818c02).**
   - fresh.e2e: 24 PASS / 0 FAIL; archive.test: 71 PASS / 0 FAIL.
   - Provision took 1065s, inside the 1200s budget, and ended READY yes.
   - hero5z3: 5/5 with gpt-6.1-sol, 55..88s per case.

## 2. What it bundles (plan 09 pins)

Bundles are used instead of submodules or builds: git-lfs works like a docker pull, and nothing is compiled on the target box.

| bundle (archive/) | content | pin |
|---|---|---|
| oa-image-5d233bd (12 parts) + OA_IMAGE.PIN | OfficeAgent image layers | OA 5d233bd = bench PIN_OA (bdb9d30 + 132 W6A + 135 H) |
| alserver.00..64 (65 shards) | built augloop-workflows tree (AL) | AL eef287f |
| core.prg_26.04 + core.PIN | prg core + bin2md | cluster core.PIN as of round 07/09 |
| wwwrootsdx | wserver (Excel web host + MCP) | |
| datasets-hero5.5 | hero5: 5 heroes (505/209/76/411/ids32), model-free grader, prg-ask SQL | CD 3fa85e5a5d |
| lserver, tserver, wv2-149, emacs/tmux/container-tmux, dev.base.azl3.0 | local servers, token server, WebView2, tools | |
| ssg_agent (gitlink) | skills + bench dispatch | ssg 61044da |

## 3. How it follows upstream

Upstream is followed by hand: a "follow upstream" plan re-pins the bundles. There is no timer, by user design.

| round | date | pins moved |
|---|---|---|
| 06 | 10-24 | core = cluster d2d6df14, bin2md 7856bea, ssg c32dc63 |
| 07 | 10-27 | core = cluster 5553e29a, b2m 0a3f6fb, ssg c10708c, AL 2be1af27; install.sh refreshes AL on resume via the `.al_pin` stamp. OA and DS were explicitly left out. |
| 09 | 10-29 | OA 5d233bd (oa-image bundle), AL eef287f, ssg 61044da, h20 -> hero5 (hero standard v2: ask, big tables, fast SQL, no LLM judge) |

The lag behind the bench stack is one round. After 09, the wave-6 / 137 Z stack (EAEval e834fce9eb and later AL/ssg tips) has not been re-bundled.

## 4. Plan status (workspace .github/REPL 01..09)

| plan | state | open |
|---|---|---|
| 01 provision | MEASURED (10-17..20) | -- |
| 02 fix.wserver | Goal [2/5] | stages 0..9 OK after `wsl --shutdown` with no manual step; STAGE=10 OK before the CLI opens (E.5); survive a Windows reboot within 5 min (D.2, user: "even standalone need survive reboot") |
| 03 al+kiss | Goal [1/4] | G1 wserver env switch routes the built-in pane via AL :11040; G2 side by side in one session; G4 field c17+helix+laptop; A.4 TokenServer user for the corp UPN blocks B..E; D4 the helix tree is dirty and needs the user's ok |
| 04 h20.bundle.refresh | DONE [4/4] | -- |
| 05 standalone.install.fix | Goal [2/3], phases A..F,Z DONE | G3: a bare `ssg bench ctxcore` live run on laptop + c17 (so far only a dry-run dispatch on helix) |
| 06 / 07 follow upstream | DONE | -- |
| 08 install.e2e.helix | DONE [2/2] | -- |
| 09 hero5.bundle.latest | DONE [3/3] | the Z.3 placeholder: hero5 -> hand-made multi-turn cases |

## 5. Real installs and what broke

| date | box | broke | fix |
|---|---|---|---|
| 10-22 | laptop | watcher exit reported as rc=1; `ssg bench ctxcore` stalls | 4d5af02, d1447bf (evidence); WatchInit timeout c4a88b7 |
| 10-23 | all Windows | corp IT MDEE-NodeJSEOL removes Node v18 | pin Windows Node v24.22.1 (ab01d45) |
| 10-26 | laptop | a stale ssg_agent submodule on resume gives L3 FAIL | 7753887 |
| 10-26 | cloud PC HBMZA | Set-Acl under pwsh 7 breaks the WIN step, RESULT=FAIL. Wall clock: 841s from bootstrap to CLI, of which WSL INIT 772s and distro 34s | 24393e2; .wslconfig memory=75%, swap 16GB (1f53a61) |
| 10-27 | CPC-859WW | report says DRYRUN, RESULT=PLAN (not a real install) | truthful report: 1fac21b, e3886fa |
| 10-28 | helix HBMZA | install-report hung for 900s (SIGTTOU), then the evidence was STALE | probes run under setsid + timeout (f2cbd61); heartbeat spam fixed (0ffdaac); a fresh run was OK at 4265e4f |
| 10-29 | DESKTOP-MTU7IN0 (report 97ce289) | REAL run: stages 0..8 OK. **STAGE=9 FAIL**: the mcr pull of officeagent-base:hash-93f95d072562 hit a connection reset. That cascades to STAGE=10 FAIL (grader absent, lane off, win-6010) and L3 augloop-workflows=NOCHECKOUT | **none in git -- open** |
| 10-30 | new laptop | `wsl --install --web-download` returns 403 (GitHub API rate limit), even after a reboot | RESULT=REBOOT_NEEDED (2fd4524); fallback to a pinned WSL 2.7.14 MSI from the plain release URL; RebootPending now counts only EnablePending WSL features, because CBS/WU keys stay set on managed laptops (cd5c47a). c17 is verifying this live. |

Every field install so far has found a new defect, and each one was an environment problem, not an installer logic bug. Each defect became a fix commit within hours, because the install-report pushes its evidence into git.

## 6. Frontier / kiss lens

**Worked**
- A one-line entry point and an idempotent resume.
- Stage lines with rc = first failing stage, so a single grep gives the verdict.
- Bundles instead of builds: no OA build on the target, and provisioning fits in 1065s.
- The install-report is pushed as evidence, so field failures arrive as commits and no one has to relay them.
- KISS held: plan 08 added no new tool. The report decides.

**Hurt**
- The container e2e (fresh.e2e on c17) is green but cannot reproduce Windows-side failures: corp policy, pwsh 7, the GitHub 403, mcr resets. Every one of the 5 field defects slipped past it.
- Network pulls have no retry: one mcr reset fails stage 9 and everything after it.
- Following upstream by hand takes a full plan each round (06, 07, 09), so the bundles trail the bench stack by one wave.
- The two user-ruled goals are still open after a week: reboot survival (02) and the AL route for the built-in pane (03, blocked on the TokenServer UPN).

**Frontier choice for next wave:** add a Windows-side field gate (helix plus a reboot) to every follow-upstream round, instead of relying on the container e2e alone. That costs about 20 min of a helix box per round and closes the class of defect that has hit every real install.

## 7. Open items

| # | item | owner hint |
|---|---|---|
| 1 | stage 9: retry/backoff on the mcr base pull, or bundle the base layer too (MTU7IN0) | workspace install.sh |
| 2 | 10-30 WSL 403 fallback (cd5c47a): confirm the field result on the new laptop | c17 (live) |
| 3 | 02 D.2: reboot survival within 5 min on helix | 02 |
| 4 | 02 E.5: STAGE=10 OK before the CLI opens on c17 + helix | 02 |
| 5 | 03 G1/G2/G4 + A.4: the TokenServer corp UPN blocks the AL built-in pane | 03 |
| 6 | 05 G3: a live bare `ssg bench ctxcore` on laptop + c17 | 05 |
| 7 | re-pin to the post-w6 stack (OA after 5d233bd, AL/ssg tips from 135/137, EAEval e834fce9eb) | next follow-upstream round |
| 8 | 09 Z.3: hero5 -> hand-made multi-turn cases | 09 follow-up |

## 8. What the next wave must ship through it

1. **Wave-6 final stack as bundles.** One follow-upstream round taking OA, AL, ssg, b2m, and datasets from the 137 Z pins. Done when archive.test, fresh.e2e, and a helix REAL install all report OK.
2. **Resilient network stages.** Retry the mcr pull and the WSL download (the 403 fallback is already in), and add a resume note in the report.
3. **Reboot survival (02).** Test it in the same round.
4. **Live bench through the installed box (05 G3).** `ssg bench` hero5, so a standalone user gets the same score path as the cluster.
5. **AL built-in pane (03).** Only after the TokenServer UPN (A.4) is solved; otherwise keep it HALT.

## 9. Addendum from c17 (10-30)

These are measured facts that the sections above do not include:

- **Core bundle drift.** The core.PIN build (bin2md 0826e38, prg 61044da, built 10-24) is 462 cluster commits behind. 33 of those touch prg/bin2md paths. The OA and AL bundles are newer than core.
- **hero5 onx vs offp** (hero5zp, 3 rounds, gpt-6.1-sol). onx passed 15/15 and offp 14/15. Median wall onx/offp in seconds: 209 74/51, 411 63/62, 505 57/38, 76 58/57, ids32 85/46. onx is never faster, so the standalone default should be chosen on latency evidence.
- **bootstrap.test** shows 42 PASS / 1 FAIL. The fail is the (b) EXCEL baseline on c17, which also fails before cd5c47a. Fix that test before the next wave uses it as a gate.
- **WSL 403 root cause.** `wsl --install` looks up the GitHub releases API, which returns 403 under rate limit or the corp proxy. The plain release-asset URL returns 200. That is why cd5c47a falls back to the pinned `wsl.2.7.14.0.x64.msi`. The fallback has no field result yet.
