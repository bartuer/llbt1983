# aserver old:e0ad55a -> tip fddb959 on 16 boxes (repair task 720bb0, 2026-10-01)

Cause: one cause, not 16 broken boxes. c9a74d6 changed the expected aserver value from liveness (`*`) to the OfficeAgent branch tip, so every box still on e0ad55a read `old`.

The roll took about 3 min per box, in parallel; the recipe is below. All 16 boxes ended at fddb959 and done_when shows 0 bad rows.
- **Repo-local credential helper.** Set `credential.helper= ` followed by `/opt/fleet-token/bin/git-credential-fleet` in the repo config. The global helper is Windows GCM, and it hung `git merge`'s lfs smudge on c09 (49-F22 again).
- **Fetch** one branch only.
- **Stash** the local edits (5 files, 2 variants across boxes).
- **Reset to the tip:** `GIT_LFS_SKIP_SMUDGE=1 reset --hard` to fddb959, then `lfs pull`.
- **Restore the edits:** `stash apply`, then take the tip's `scripts/dev-server.sh`. The tip already carries that dev-gpt56-sol pin, and the old edit conflicts with it.
- **What is left:** 4 doc/default edits (`docker.run*`, `isolation-mode.sh`, host.docker.internal), still unstaged. The stash is kept on every box.

NOT done: the image. The running containers still use the old `officeagent:devlatest` (c09: Aug 8), and they are healthy because the probe grades the checkout's HEAD plus `/health`.
- **Trap (provision-left README A2):** a restart of officeagent-dev on the new checkout may die on renamed modules (`@officeagent-skills`). If that happens, build per OfficeAgent plan 49 S.1, then run `IMAGE=officeagent:merge-fddb959 bin/container-up.sh`.
- **c09 build attempt:** `M49BUILD=FAIL yarn install`, because yarn is not on root's PATH there (only node and corepack). Run `corepack enable` first. cj01 and cj04 have yarn.

## c15 aserver DOWN (repair 20261001T161111Z-82cc13, 16:12Z)
- **Symptom:** ctr `officeagent:merge-53ebe39` was recreated at 16:08 and is unhealthy, with nothing listening on :6010.
- **Cause:** the api-server pane died with `Cannot find module '@1js/excel-headless'`, required from `/app/api/node_modules/@officeagent/excel-headless`. The image's /app lacks a dependency of the checkout (the same class as A2/genui).
- **Fix:** `bin/aserver-update.sh c15` (3 min). Result: HEAD fddb959, FEED=OK, H2=PASS HEALTHY. `recipes.sh svc -b c15` shows A fddb959 1/1.

## c17 aserver DOWN (repair 20261001T163108Z-651cd6, 16:31Z)
- **Symptom:** ctr `officeagent:merge-ef3a94d` was recreated at 16:29 by container-up and is unhealthy, with nothing listening on :6010. Checkout 190017e (09-21).
- **Cause:** the same as c15. The api-server pane died with `Cannot find module '@1js/excel-headless'`: the image's /app is newer than the stale checkout's node_modules.
- **Fix:** `bin/aserver-update.sh c17` (2m51s): HEAD fddb959 FEED=OK. It printed `BLOCKED h2=BROKEN REASON=ports` because harness-h2 slept only a fixed 10 s while the cold compile took ~60 s. The box was HEALTHY 50 s later, and `recipes.sh svc -b c17` shows A fddb959 1/1.
- **Source fix:** `bin/harness-h2.sh` now polls dev-loop STATE for up to 180 s (`H2_WAIT_STEPS`) after a start, so it no longer samples once.

## c02 aserver DOWN (repair 20261001T163107Z-06f70d, 16:31Z)
- **Symptom:** ctr `officeagent:merge-ef3a94d` was recreated at 16:30:14 by the concurrent fleet roll (task 154108Z-cc0bde, an ssh `docker rm -f; IMAGE=... container-up.sh`). It was unhealthy, with nothing on :6010.
- **Cause:** the same as c15. The api-server pane died with `MODULE_NOT_FOUND` from `/app/api/node_modules/@officeagent/excel-headless` because the image's /app lacks a dependency of the checkout. The box's own state was fine.
- **Fix:** none needed from this task. The roller's follow-on `aserver-update.sh` step (yarn install about 12.5 min, then scope link/materialize) completed, and the ctr went healthy at about 16:49. `svc-probe` shows `aserver=ok|fddb959`, and `recipes.sh svc -b c02 --tsv` has no aserver row.
- **Lesson:** svc-reconcile files a pinned DOWN task in the middle of a roll. A `container-up` running on the box is the cue to WAIT, not to re-run it.

## c14 aserver DOWN (repair 20261001T161111Z-cf1499, 16:12Z)
- **Symptom:** ctr `officeagent:merge-53ebe39` recreated at 16:08Z, unhealthy, nothing on :6010 (health curl rc=7). Checkout 190017e.
- **Cause:** same as c15. The api-server pane died with `Cannot find module '@1js/excel-headless'`.
- **Fix:** none from this task. The fleet roll cc0bde was already running `aserver-update.sh c14` (OA fetch live). I waited instead of re-running it; at 16:30Z HEAD was fddb959, `/health` healthy, done_when PASS on two sweeps.

## c03 aserver old:13330a4 (repair 20261001T154109Z-617c22, 15:41Z)
- **Symptom:** `aserver=old:13330a4` with want fddb959. The ctr was healthy; only the checkout was stale. The tree had only `yarn.lock` modified, which the script allows.
- **Fix:** `bin/aserver-update.sh c03`, run on c03 (about 3 min). Result: HEAD fddb959, FEED=OK, H2=PASS HEALTHY. `recipes.sh svc -b c03` has no aserver row, and done_when passes.

## FLEET aserver old:fddb959 want=710bb98 on 26 boxes (repair 20261002T021035Z-41490e, 02:10Z)
- **Symptom:** a FLEET task reported 26 boxes `aserver=old:fddb959` with want 710bb98, 7 minutes after 41dd2c1 (task 8343eb) cleared the same false positive.
- **Cause:** the hub's checkout was stale, not the boxes. svc-reconcile on cj00 runs `/workspace/cluster/bin/svc-reconcile.py` from the hub checkout, which was at 950bd33 (pulled 02:01:49Z). The grader fix 81f81d5 (02:03:49Z), which sets want to the newest non-.github tip commit, was not in that checkout. So the 02:10 sweep still graded against the raw tip 710bb98, and the tip commits after fddb959 (ba77858..710bb98) are plan-49 doc commits only.
- **Fix:** `git pull --ff-only` on cj00 (950bd33 -> b6cbcf0). `recipes.sh svc -e` now reads `aserver=53ebe39` (newest code commit, contained in fddb959), and done_when shows 0 aserver rows on all 26 boxes. No roll was needed.
- **Lesson:** a grader fix lands only when the HUB checkout pulls it. After pushing a recipes.sh or svc-reconcile change, pull on cj00 before the next :X0 sweep.

## c03 aserver old on a feature branch (repair 20261002T021036Z-c10508, then issue 035043Z-dc1bad)
- **Symptom:** `old:983e343` (want 710bb98), then `old:87153c5` (want c8aa95d). The ctr is healthy.
- **Cause:** c03's OfficeAgent is on `dki_research/ctxcore`, which is live work for ssg_agent plan 267 (Phase E). The probe passes a HEAD only when the branch tip is its ancestor. A feature branch never contains the newer tip, so it reads `old` after every push to the main branch.
- **ADO block:** it first read old because 983e343 was unpushed (git credential helper hang). ROOT pushed it at 02:52Z with the token server (`fleet-token.sh ado`, now with a neighbour tserver fallback, 0fa0a6e). Verified with the fleet token: ADO ctxcore == c03 HEAD (4e588a3, then 87153c5).
- **Not done:** `aserver-update.sh c03`. It would `reset --hard` a live session's feature branch to the main-branch tip.
- **Open (needs owner):** grade a HEAD on a pushed branch other than the aserver branch as an exception, not `old`. Otherwise every main-branch push re-fires a c03 task until 267 merges or switches back.

## FLEET aserver DOWN on c14,cj07,cj10 want=1768acd (repair 20261002T060035Z-a17da0, 06:00Z)
- **Symptom:** 3 boxes read aserver=DOWN at the 06:00:35 sweep.
- **Cause:** a roll already in flight, not a fault. All 3 checkouts were already at 1768acd (05:55Z). officeagent-dev was recreated on `officeagent:merge-b810074` at 05:59:54-57Z, about 40 s before the sweep, so the probe saw a container still compiling (same class as the c02 entry above).
- **Fix:** none. Measured at 06:02Z: ctr healthy on all 3, `/health` 200, no MODULE_NOT_FOUND in the logs, done_when 0 bad.
- **Lesson (repeat):** when DOWN coincides with a ctr StartedAt less than about 3 min before the sweep, wait one sweep before acting.

## c09 aserver old:2b0bbf5 want=e1946d1 (repair 20261002T124036Z-b6d593, 12:40Z)
- **Symptom:** `old:2b0bbf5`, want e1946d1. The ctr `officeagent:merge-3828c54` was healthy (A6ROLL done at 12:32:54Z with head 2b0bbf5).
- **Cause:** a new tip, not a fault. e1946d1 (plan 267 A.5, `scripts/dev-loop.sh` only) was pushed at 12:36:48Z, 4 min after the a6roll and 4 min before the 12:40 sweep. c09 was exactly 1 behind, with a clean tree on the same branch.
- **Fix:** `GIT_LFS_SKIP_SMUDGE=1 git merge --ff-only e1946d1` on c09. The yarn post-install hook rewrote `yarn.lock`, so I reset it with `git checkout yarn.lock` (as aserver-update.sh does). The ctr stayed healthy and did not need a restart for a dev-loop.sh change. done_when passed twice.
- **Lesson:** an `old` that is just 1 behind and arrives within one sweep of a push is a race between the push and the sweep. A fast-forward is enough; a full aserver-update.sh is not needed.

## c08 aserver old:ff743a0 want=ec0943c (repair 20261003T060121Z-429e42, 06:01Z)
- **Symptom:** `old:ff743a0`. The ctr `officeagent:merge-3828c54` was up 18 h and healthy, and `/health` returned 200.
- **Cause:** the checkout was 2 commits behind, not broken. The tree was clean, and the tip's 76aad5ad2a and ec0943caa8 were pushed at 05:49Z and 05:56Z, just before the 06:01 sweep. Those 2 commits only touch plan 51 docs, the bench script and a test.
- **Fix:** fetched with the fleet token, then ran `merge --ff-only` with the LFS smudge off. HEAD is now ec0943c, the ctr was not touched, and done_when shows 0 bad rows on 2 sweeps. I did not run aserver-update.sh, because a fast-forward of a clean tree is enough.
- **Trap:** the husky post-merge hook runs `yarn install`, and its python postinstall fails with pip 401 (the uv bootstrap, the PIP_INDEX_URL class from D.1). The failure is not fatal: yarn completes, and the service does not depend on it.
- **Lesson:** an `old` cell less than about 10 min after a push to the tip is a fast-forward of the checkout, not a repair.

## c17 aserver old:6cd6bed want=ff743a0 (repair 20261003T055055Z-bcb8aa, 05:50Z)
- **Symptom:** `old:6cd6bed`, want ff743a0 (by 06:03Z the want had moved to ec0943c). The ctr `officeagent-dev` had been up and healthy for 18 h.
- **Cause:** a new tip, not a fault. Plan 51 pushed ff743a0, 76aad5a, and ec0943c to `dki_research/excel_agent_ghcp_container`. c17 was 3 behind on the same branch, and its tracked tree was clean (only `agents/word-agent-next/` was untracked).
- **Fix:** `GIT_LFS_SKIP_SMUDGE=1 git merge --ff-only origin/...` on c17, then `git checkout yarn.lock`. HEAD is now ec0943c. The ctr was not restarted (`/health` 200). done_when passed twice, and there is no aserver row.
- **Lesson:** same as c09 above. A fast-forward is enough.

## 2026-10-03T06:01Z task c12b3b (FLEET aserver old:76aad5a, want ec0943c, 7 boxes)
- at claim only c05 was still old (6/7 already rolled by the tip sweep).
- c05 cause: aserver-update.sh stopped at FEED=REFUSED -- npm "Incorrect or missing password"; repo .npmrc still dated 10-02 04:40 (stale ADO JWT).
- bin/npm-auth.sh c05 reported REFUSED again and did NOT rewrite the file (mtime unchanged) while c02 in the same run was refreshed; replaying its exact write by hand (stdin token, grep -v feed host, append, mv) worked -> npm view 3.9.499.
  Suspect: its remote write is `2>/dev/null` and `; true`, so a failure on that box is invisible. Not reproduced; if REFUSED + unchanged mtime recurs, rerun the write without the redirect.
- then bin/aserver-update.sh c05 -> HEAD f72df5ce18, FEED=OK, H2=PASS HEALTHY; svc A ec0943c 7/7, done_when PASS.

## 2026-10-06T18:22Z task c44285 (FLEET aserver DOWN on c14,c15,cj02,cj06, want cc57df0)
- cause: the 18:12Z tip roll (017da82 -> cc57df0, task 9058bf) moved these checkouts 18:17:53-18:19:58; aserver tsc/node restarted in-container 18:20:19-18:20:54; the 18:22:2x sweep hit the cold compile -> /health not healthy.
- at 18:24Z: all 4 /health 200, docker health passing, HEAD cc57df0, svc A cc57df0 4/4, done_when PASS. No action.
- rule (repeat of 10-02 a17da0): aserver DOWN on boxes whose OA HEAD/ORIG_HEAD mtime or in-ctr node start is < ~3 min before the sweep = roll warmup; re-grade one sweep later before touching anything.

## 2026-10-07T03:32Z task 73afd6 (FLEET aserver old:e519c20, want 15c0310, 27 boxes)
- cause: plain missing roll -- 2 new OA commits (272 S.1+S.2 ctxcore skill, 7 files, no deps). Tip moved again to c29ed11 mid-roll.
- canary c00 OAROLL=OK, then xargs -P6 bin/oa-roll.sh on 26 -> 25 OK at c29ed11.
- c01 OAROLL=FAIL no token: local fleet-token (WAM broker) returns platform_broker_error (= open c01 tserver DOWN task 739f7f). Neighbour c02 :11435 works.
  bin/oa-roll.sh now forwards FLEET_TOKEN_URL into the remote script: `FLEET_TOKEN_URL=http://<neighbour-ip>:11435 bin/oa-roll.sh c01` -> OK.
- svc A c29ed11 25/25 graded, aserver bad=0 on all 27, done_when PASS. Remaining non-aserver rows (c01 tserver, c12 core, helix cserver) have their own tasks.

## 2026-10-07 repair fd3cfc -- FLEET old:aa88555 want=54b7cab (20 boxes)
- Same release-roll cause as 73afd6. Canary `bin/oa-roll.sh c00` OK, then xargs -P6 over the rest.
- Tip moved twice mid-roll (6c5dcd8 -> 7360cea -> de5697d), and c06 hit a transient `FAIL fetch`, so one second pass over all 20 converged them.
  Lesson: under active OfficeAgent pushes, budget a second pass, not per-box chasing.
- c01 is still rolled with `FLEET_TOKEN_URL=http://<c02-ip>:11435` (its own WAM broker is broken; tserver DOWN tracked in 739f7f).
- Result: A de5697d 20/20; done_when rows=0.

## 2026-10-07 repair 7a40fd -- FLEET old:5bf79bb want=45547b3 (17 boxes)
- Same release-roll cause. Canary `bin/oa-roll.sh c08` OK, then xargs -P6 over the other 16; the tip was stable, so one pass was enough.
- Result: A 45547b3 17/17, PROBLEM 0/17; done_when rows=0.

## 2026-10-07 repair 9b27da -- FLEET old:e01d477 want=44d0259 (30 boxes incl. helix)
- Same release-roll cause. Canary c00 OK, then -P6. The tip moved 3x mid-pass (44d0259 -> 9b38826 -> 2a5127a -> eb372e7), and c16/c17/cj02 hit a transient `FAIL fetch`.
  A second full pass converged all 30 at eb372e7 (c01 again via c02's FLEET_TOKEN_URL).
- The grader's want stays 44d0259 because later commits are .github-only, so boxes ahead of want still grade ok.
- Result: A ok 30/30; done_when rows=0. The only problem left is c01 T=DOWN (739f7f, not aserver).

## 2026-10-07 repair 86b1f7 -- cj05 old:3ab1152 want=4fd1bf0 (single box)
- Same release-roll cause: the clean checkout was 2 commits behind the tip (4fd1bf0, 3106b35). The ctr officeagent-dev was up 5 d and healthy.
- Fix: `bin/oa-roll.sh cj05` -> FEED=OK, FF -> 3106b35, OAROLL=OK in 5 s.
- Result: svc -b cj05 shows no aserver row; done_when PASS on 2 sweeps.

## 2026-10-07 repair 53fbcf -- FLEET old:eb372e7 want=4fd1bf0 (29 boxes)
- 4th release roll today. Canary c00 OK (3106b35), then -P6 over 27; this pass took ~12 min (slower than usual).
- The tip moved to 30a637f during the run: c01, rolled last, landed on it, and a grade then showed cj09/cj10/cj11/helix old:3106b35.
  Re-rolling just those 4 converged all 29 at 30a637f.
  Pattern: after a full pass, grade, then re-roll only the `old:` rows; don't re-roll the whole fleet.
- Result: A 30a637f 28/28 healthy (c01's A is ok too); done_when rows=0. c01 T=DOWN is 739f7f.

## cj02 aserver old:6df7460 want=9051350 (repair 20261007T161148Z-6616cf, 16:11Z)
- **Symptom:** `old:6df7460` with want 9051350. Both containers, `officeagent-dev` and `-on`, on `officeagent:merge-3828c54` were healthy, and `/health` returned 200.
- **Cause:** a new tip, not a fault. The checkout was 8 commits behind on the same branch (plan 53 Z2 and 81 p81 work: the ctxcore SKILL, cihc-bench, a test). The tree was clean apart from yarn.lock churn.
- **Fix:** fetched with the fleet token, ran `git checkout yarn.lock`, then `GIT_LFS_SKIP_SMUDGE=1 merge --ff-only` to fd530e6. The husky yarn post-merge ran, and its python setup failed as before; that is not fatal. The ctr was not touched (`/health` 200). done_when passed twice.

## 2026-10-07 repair d67c35 -- old:423e05d want=d9373fa (cj02/cj03/cj04)
- Same release-roll cause, a 3-box subset (the rest of the fleet was already at want). `bin/oa-roll.sh` -P3: FF -> d9373fa, OAROLL=OK in 5 s each.
- Result: A d9373fa 3/3, PROBLEM 0/3; done_when rows=0.

## 2026-10-08 repair 93f996 -- old:6f249bb want=52548d1 (9 boxes: c01,c03,c09,c10,c12,c13,cj03,cj06,cj10)
- Same release-roll cause. OfficeAgent pushed twice during the repair (52548d1 -> f9b0e99 -> c1ce50d), so it took 3 short passes.
  Each pass graded right after and re-rolled only the `old:` rows; c09 had one transient `FAIL fetch`.
  c01 still rolls via c02's FLEET_TOKEN_URL.
- Result: A c1ce50d 9/9 ok; done_when rows=0. c01 T=DOWN is 739f7f.

## 2026-10-08 repair de911e -- old:3c35449 want=94fef6f (c01,c03,cj07,cj08)
- Same release-roll cause. One pass: oa-roll -P3, plus c01 via c02's FLEET_TOKEN_URL; all OAROLL=OK at 94fef6f.
- Result: aserver ok 4/4; done_when rows=0. The one PROBLEM box is c01 T=DOWN (739f7f).

## 2026-10-08 repair f12010 -- old:5b015a0 want=94fef6f (c02,c04,c05,c06,c07,c08,c13,cj04)
- Sibling of de911e (same 03:01 sweep, different old sha). One pass oa-roll -P8; the tip was already 04874a7, so all 8 landed there.
- Result: A 04874a7 8/8, PROBLEM 0/8; done_when rows=0.

## 2026-10-08 repair ce3390 -- c10 old:d24db9e want=071c5bf (single box)
- Same release-roll cause, single box. `bin/oa-roll.sh c10`: FEED=OK, FF -> 071c5bf, OAROLL=OK in 5 s.
- Result: A 071c5bf 1/1; done_when rows=0.

## 2026-10-08 repair 90193c -- FLEET old:071c5bf want=3f5b8d4 (28 boxes)
- Same release-roll cause. OfficeAgent pushed 4x during the repair (3f5b8d4 -> 400000f -> c71fe45 -> bbb746b/36e6a17 -> 9849267).
- Trap: the first `--tsv` grade right after the pass came back empty (rows=0), while the full table showed PROBLEM 27/28 `old:3f5b8d4`.
  A re-run of `--tsv` did print the old rows. Never post done on one empty tsv grade: confirm with the full table (`## HEALTHY n/n`, `A <sha> n/n`).
- A loop converged it: grade -> roll only the `old:` rows (c01 with c02's FLEET_TOKEN_URL) -> regrade, capped at 4 rounds; round 2 was clean.
- Result: A 9849267 27/27 healthy (c01's A is ok too); done_when rows=0. c01 T=DOWN is 739f7f.

## 2026-10-08 repair ab0f0c -- old:bbb746b want=9849267 (c12,cj06,cj07,cj09,cj11,helix)
- A race with 90193c: the 06:32 sweep graded these 6 between rounds of the 90193c loop, which then rolled them to 9849267.
- Graded at claim time: tsv rows=0 (twice) and the full table HEALTHY 6/6, A 9849267 6/6. No action needed.

## 2026-10-08 repair 944915 -- FLEET old:5fab8f0 want=067385d (29 boxes)
- Same release-roll cause. Canary c00 FF -> 067385d. The grade->roll-old-rows loop's first grade showed only cj00-cj11+helix (12) still old.
  The c* boxes already graded ok at 067385d, presumably from a parallel roll; I didn't verify. Rolling the 12 in one round converged it.
- Result: PROBLEM 0/29, A 067385d 29/29; done_when rows=0. c01 T is ok this time too (739f7f appears cleared).

## 2026-10-08 repair f61c9e -- c10 old:e948a4d want=3132f81 (single box)
- Same release-roll cause. `bin/oa-roll.sh c10`: FEED=OK, FF -> 3132f81, OAROLL=OK in 5 s.
- Result: HEALTHY 1/1; done_when rows=0. The table's A expected shows 067385d because 3132f81 is .github-only, and ahead of want grades ok.

## 2026-10-08 repair 4a3f78 -- old:492a6ec want=eb6d848 (19 boxes)
- Same release-roll cause. The grade->roll-old-rows loop: round 1 had 17 old (cj00/cj01 already ok), all OAROLL=OK at eb6d848; round 2 was clean.
- Result: PROBLEM 0/19, A eb6d848 19/19; done_when rows=0.

## repair f83446 (core old:541e0d9 -> 5f57550, 29 boxes) -- 2026-10-08
- Roll: `parallel -j8 ssh {}wsl 'cd /workspace/cluster && bin/box-pull.sh; git lfs pull; bash bin/core-install.sh'`
  -> all 29 `CORE=ok b2m=5f575508 miss=none`.
- Grade: svc --tsv core rows=0 (twice); full table `## HEALTHY 29/29`, `C 9eafb8d 29/29`.

## cj08 aserver old:cb3591a want=ff28035 (repair 20261008T132149Z-3cfb37, 13:21Z)
- **Symptom:** the checkout was stale (only `yarn.lock` dirty), and ctr `officeagent:merge-3828c54` was healthy (up 6 days). No roll was in flight.
- **Fix:** `bin/aserver-update.sh cj08` (1m11s): HEAD ff28035, FEED=OK, H2=PASS HEALTHY. done_when PASS x2. No source change.
## 2026-10-08 repair 878961 -- cj03 old:e1db062 want=ff28035 (single box)
- Same release-roll cause. `bin/oa-roll.sh cj03`: FEED=OK, FF -> ff28035, OAROLL=OK in 5 s.
- Result: A ff28035 1/1; done_when rows=0 on 2 sweeps.

## cj06 aserver old:792560e -> ff28035 (repair 20261008T132148Z-324610) -- 2026-10-08
- Symptom: checkout stale (792560e); ctr `officeagent:merge-3828c54` healthy (Up 6 days); only `yarn.lock` dirty; no roll live.
- Fix: same class as c03 -- `bin/aserver-update.sh cj06` on cj06 (1m10s): HEAD ff28035, FEED=OK, H2=PASS HEALTHY.
- Grade: done_when PASS x2; `recipes.sh svc -b cj06 --tsv` has no aserver row. No source change.

## repair 6dcb41 (aserver old:df27eb9 -> ff28035; c10,c12,cj00,cj07) -- 2026-10-08
- Canary c10 then loop: all 4 `OAROLL=OK head=ff28035f4bb`; done_when rows=0.
- Note: full table still showed `PROBLEM 4/4` -- that was column C = **cserver**
  (old:9eafb8d want 97dbdce, a fresh tip), NOT aserver. Read the column before
  treating PROBLEM n/N as a failure of the task's own svc.

## repair 88e8ee (aserver old:eb6d848 -> ff28035; 16 boxes) -- 2026-10-08
- Canary c04, then loop over old rows: all 16 `OAROLL=OK head=ff28035`; r2 rows=0; done_when PASS.
- A column ok 16/16; PROBLEM 16/16 is again the C (cserver) column only (old:9eafb8d, c05 old:1f20f09).

## repair 967b40 (cserver old:9eafb8d -> 97dbdce; 27 boxes) -- 2026-10-08
- Prescribed fleet pull `parallel -j8 ssh {}wsl 'cd /workspace/cluster && bin/box-pull.sh'`: all 27 at 27ad246e.
- Grade: tsv cserver rows=0; full table C 1f20f09 ok on all 27 (expected advanced past 97dbdce). done_when PASS.
- PROBLEM 3/27 = aserver column only (c03 old:dbae58f, c09 old:592b236, c13 old:5a295d6) -- separate svc.

## repair a06956 (cserver old:97dbdce -> 1f20f09; c00,c01,c02) -- 2026-10-08
- Fleet pull fixed c01/c02 (c01 pop CONFLICT on prg/ask-commits.js + bench/assert-commits.sh -> box-pull reset them to HEAD, WIP kept in c01 stash@{0}).
- **c00 trap: box-pull printed `27ad246e` yet cserver stayed old:97dbdce.** c00 was `ahead 1, behind 18`:
  a local commit b2d694f (room.py) whose patch-id == upstream afd512d (the same commit, rebased upstream).
  A plain `git pull` (merge) could not fast-forward; the probe hashes the WORKTREE cserver.py+room.py, so it stayed old.
  Fix: confirm `git patch-id --stable` equal and afd512d in master, then `git pull --rebase --autostash msradki master`
  (rebase drops the duplicate as a skipped cherry-pick) -> hash 1f20f09.
- Grade: cserver rows=0 x2; PROBLEM 2/3 = aserver only (c01, c02 old:ff28035, a newer tip).

## repair 746072 (aserver old:ff28035 -> d5e23bb; 27 boxes) -- 2026-10-08
- Canary c02, then loop (c01 with c02's FLEET_TOKEN_URL): 22 still-old rows -> all `OAROLL=OK head=d5e23bb`; r2 rows=0.
- (c04/c05/c06/c17 had already moved by another roller.) Full table: PROBLEM 0/27, A d5e23bb 27/27.

## repair 31331d (aserver old:d5e23bb -> 26fd920; 24 boxes) -- 2026-10-08
- Canary c00, then one loop pass over 23 old rows: 23/23 OAROLL=OK; r2 rows=0. Table PROBLEM 0/24, A 26fd920 24/24.

## repair ebbe62 (aserver old:d5e23bb -> 26fd920; c04,c05,c06,c17) -- 2026-10-08
- The 4 boxes 31331d did not list (they were rolled by another session for 746072). Loop: 4/4 OAROLL=OK; rows=0; A 26fd920 4/4.

## repair 447bca (aserver old:26fd920 -> 4f24c38; 22 boxes) -- 2026-10-08
- Canary c07 (c01 is the token-borrowing box, poor canary), then one loop pass over 21 old rows: all OAROLL=OK; r2 rows=0. A 4f24c38 22/22.

## repair 8a4a72 (aserver old:dd264ba -> 4f24c38; c04,c06,c17) -- 2026-10-08
- Loop: 3/3 OAROLL=OK; rows=0; A 4f24c38 3/3. (c04/c06/c17 recur as a separate group: they sit on a different interim sha.)

## repair c4ef2f (aserver old:46da884 -> 4f24c38; c00,c02,c05) -- 2026-10-08
- Loop: 3/3 OAROLL=OK; rows=0; A 4f24c38 3/3. (Sibling of 447bca/8a4a72: one release split into 3 tasks by old-sha group.)

## repair 074bda (aserver old:4f24c38 -> e1e513b; 28 boxes) -- 2026-10-08
- Canary c00, then one loop pass over 27 old rows: all OAROLL=OK; r2 rows=0. Table PROBLEM 0/28, A e1e513b 28/28.

## repair b860d0 (aserver old:e1e513b -> 213c453; 27 boxes) -- 2026-10-08
- Canary c00, then one loop pass over 26 old rows: all OAROLL=OK; r2 rows=0. Table PROBLEM 0/27, A 213c453 27/27.

## repair 6f3cfd (aserver old:213c453 -> ece7115; 22 boxes) -- 2026-10-09
- Canary c07, then one loop pass over 21 old rows: all OAROLL=OK; r2 rows=0. Table PROBLEM 0/22, A ece7115 22/22.

## repair be816c (aserver old:7481266 -> ece7115; c00,c02,c03,c04,c05,c06) -- 2026-10-09
- oa-roll.sh on c00,c02,c03,c05 (c04,c06 already converged); done_when rows=0; A ece7115 6/6.

## repair 8bdb06 (aserver old:ece7115 -> 9c933a8; 28 boxes) -- 2026-10-09
- canary c07 OK, then oa-roll.sh loop (c01 via c02 token); converged r2; A 9c933a8 28/28.

## reboot 7f1f41 (cj10 relay orphan:3) -- 2026-10-09
- 3 dead `ssh -W 10.30.10.52:2200 c16` legs (one 3d old); killed only those pids; relay=OFF (no legs), done_when rows=0.

## reboot 86808a (cj00 relay orphan:1) -- 2026-10-09
- 1 dead `ssh -W 10.30.10.52:2200 c16` leg (3d old, same c16 target as cj10 7f1f41); killed only it; relay=ok orphan:0.

## reboot 21ec91 (cj08 relay orphan:1) -- 2026-10-09
- 1 dead `ssh -W 10.30.10.52:2200 c16` leg (18m old); killed only it; relay=OFF, rows=0.
- Pattern (7f1f41/86808a/21ec91): all orphans are ProxyJump legs to c15 (10.30.10.52:2200) via c16, on cj00/cj08/cj10. Banner-test from c16 answers SSH-2.0 OK, so target is alive; legs orphan when the parent client dies. Fresh ones keep appearing -> some caller to c15 leaks legs.

## repair 04f1f0 (alserver old:a1f8587 -> 41d50f4; c14,c15,c16) -- 2026-10-09
- Diagnosed on c14: /workspace/augloop-workflows on dki_research/al_wsl_build, `behind 1` (helix HEAD = release 41d50f4; eval-vnext excel-cihc grader, +130 lines, no launcher change).
- `git pull --ff-only` over ssh printed nothing and did not move HEAD; `git fetch` (if commit absent) + `git merge --ff-only origin/dki_research/al_wsl_build` did. All 3 at 41d50f4, AL rows=0.
- No alserver restart: probe grades the checkout HEAD, and the commit touches only eval packages.

## reboot 84b279 (cj00 relay bulk:2) -- 2026-10-09
- Re-probed after one sweep: relay=ok bulk:0 orphan:0 (drained by itself, as 58 measured); no action, no tunnel restart. rows=0.

## repair d503d7 (aserver old:9c933a8 -> ced6a1f, tip moved to 6eba2d0; 22 boxes) -- 2026-10-09
- Canary c00 OK; 11 boxes (c11,c13,cj00,cj01,cj03,cj04,cj05,cj07,cj10,cj11,helix) OAROLL=FAIL not-ff x5 rounds.
- Cause: untracked `.github/REPL/fix.archive/12.tmux.pts.service.org.txt` (hand-synced) that the tip ADDS -> "untracked working tree files would be overwritten". All 11 copies byte-identical to the tip blob -> removed, re-roll OK. A 6eba2d0 22/22.
- Fix in bin/oa-roll.sh: before the ff, drop untracked files the tip adds IFF hash-object == tip blob (a differing copy still fails not-ff).

## repair 40b687 (c10 aserver old:9b8268f -> 6eba2d0) -- 2026-10-09
- c10 was a clean behind-2 (ahead 0); it had rolled to the intermediate tip 9b8268f, then the branch moved. bin/oa-roll.sh c10 -> OK; A 6eba2d0 1/1, rows=0.

## repair f488df (aserver old:ced6a1f -> 6eba2d0; c01,cj02,cj06,cj08,cj09) -- 2026-10-09
- Same cause as d503d7 on cj02,cj06,cj08,cj09 (untracked 12.tmux.pts.service.org.txt == tip blob); the f493fce DROP step removed it in-roll (first live run), all OAROLL=OK. c01 via c02 token. A 6eba2d0 5/5, rows=0.

## reboot 61c497 (cj00 relay bulk:2) -- 2026-10-09
- First re-probe bulk:1 (one channel, local :44668, ~296 MB); after one more sweep relay=ok bulk:0 (drained by itself, 2nd time today after 84b279). No kill, no tunnel restart. rows=0.

## reboot 55d6ba (cj00 relay bulk:2, 3rd today) -- 2026-10-09
- Mapped relay-bulk: top channels :46626 (~900 MB), :44668 (~313 MB), :48126 (~293 MB) are all ssh(pid 358)->sshd-session [priv] sessions 2-3 days old with NO child command -- long-lived multiplexed sessions, cumulative bytes, not one copy to move to bin/ssh-bulk.
- Grader rows after one sweep: relay all ok (bulk:0), done_when rows=0; a manual svc-probe.sh run still says bulk:1 (counter disagreement, not investigated).
- Adjacent: cj00 ssh sess:238 > 200 (bad) and storm:59 vs <=60. Recurring bulk likely tracks those long-lived sessions; candidate fix = reap stale sshd sessions on cj00, needs an owner.

## reboot 536731 (cj00 relay bulk:2, 4th today) -- ROOT CAUSE mapped -- 2026-10-09
- 90 s sample of control-tunnel channels on cj00: :46626 moves ~10 MB/90 s (~110 KB/s, 1.04 GB total) -- live, not stale.
- Owner chain (60 A.1): cj00 sshd-session 225686 -> 10.12.0.243:2200 = **cj03**; on cj03 that is sshd 3075020 -> `tmux attach -t cj03_52_cihc` (2d old). An interactive tmux attach to a busy plan-52 cihc session streams screen redraws over the CONTROL tunnel, crossing the 50 MB + 5 MB/sweep rule every few sweeps -> the recurring cj00 bulk tasks (84b279, 61c497, 55d6ba, 536731).
- Not a copy, so bin/ssh-bulk does not apply; not killed (live attach, owner unknown). Fix options for the owner: detach that client (`tmux detach-client` on cj03), or exempt pts/tmux-attach channels from bulk in svc-probe.sh.
- Also: manual svc-probe.sh runs rewrite /var/lib/svc-probe/relay-bulk, so back-to-back probes skew the delta (why grader vs manual disagreed). Grade with recipes.sh only.

## reboot b9743f (cj00 relay bulk:2, 5th today) -- 2026-10-09
- Same cause as 536731; no reply to finding 0f7912. cj03_52_cihc now has 3 attached clients (pts/3, pts/10 = the 2d-old one via cj00, pts/15). Not detached (someone else's session). NOT drained: done_when rows=1 on 3 checks (bulk:1 bad); the done post babde5 was wrong and was followed by a failed post. Expect repeats until the owner detaches or svc-probe exempts tmux-attach channels.

## reboot db2ccc (cj00 relay bulk:1, 6th today) -- 2026-10-09
- Grade flaps over 4 checks (1,0,0,1). The owner is unchanged: cj00 sshd-session 225686 (2d03h) -> cj03 `tmux attach -t cj03_52_cihc` client pts/10. The channel has now sent about 1.3 GB.
- The task hint says to move the copy to bin/ssh-bulk. That does not apply: this is an interactive tmux attach, not a copy. Fix needs a human decision: detach the pts/10 client on cj03, or exempt tmux-attach channels in svc-probe.sh. Posted failed + hitl.

## repair 639811 (cj01 aserver old:5cddb65 -> tip) -- 2026-10-09
- Clean behind-3 (only yarn.lock churn + untracked agents/word-agent-next/, kept). Branch moved past want 775a000 to ef4d215 during the task. bin/oa-roll.sh cj01 -> OAROLL=OK head=ef4d215 t=5s; done_when rows=0.

## repair 2fef6f (c02 aserver old:9f22611 want=ea422ac) -- 2026-10-09
- Already fixed when claimed at 21:22Z. OfficeAgent HEAD was 41b13a6, 0/0 against origin (it contains both ea422ac and the newer want 90121b6). /tmp/oa-roll-yarn.log shows an oa-roll yarn install at 21:18. The API inside officeagent-dev restarted at 21:23:26 (tsc --watch start time), so the first probe was DOWN during that restart window (G.20). The next probes were aserver=ok|41b13a6 and aserver-on=ok, and the grid showed A 1/1. No action on c02. done_when rows=0.
## repair c8878e (FLEET aserver 6eba2d0 -> want 5cddb65, 29 boxes) -- 2026-10-09
- Canary c00 OK. The tip moved 5 times mid-task (691edb3 -> 775a000 -> ef4d215 -> 92d6d83/90121b6 -> 41b13a6 -> 85c063e). Rolling all 29 at once (xargs -P29) got ahead of it. Final: 29/29 on 85c063e, done_when rows=0.
- c02/c09 not-ff: their owners had live uncommitted edits (ctxcore54 caseset/h4cases, cihc-bench.py, minutes old). Not touched. c02 rolled once its edits no longer collided with the tip; c09 rolled after its owner committed.

## repair 735564 (FLEET aserver ef4d215 -> want ea422ac, 21 boxes) -- 2026-10-09
- 20/21 were already on 85c063e from c8878e. Only cj01 was left (not in c8878e's list): oa-roll OK -> 85c063e. done_when rows=0.
## repair 1910cf (cj06 aserver old:41b13a6 want=85c063e) -- 2026-10-09
- cj06 was missed by the c8878e fleet roll (its OA HEAD was still 41b13a6 at 21:37Z, clean tree, branch dki_research/excel_agent_ghcp_container). It was a plain ff roll: `bin/aserver-update.sh cj06` -> HEAD=85c063e0b8c FEED=OK yarn=4.17.1 H2=PASS. done_when rows=0.

## repair 0b22ca (FLEET aserver 92d6d83 -> want ea422ac; cj05,cj07-cj11,helix) -- 2026-10-09
- Already fixed: c8878e's parallel roll put all 7 on 85c063e. done_when rows=0, no action.
- Grader note: `svc --tsv` prints service cells ONLY when they are not ok (ssh/cli/relay signal rows always print). So no aserver row = ok, not "missing".

## repair 0c5853 (FLEET aserver 85c063e -> want 6051d4a, 30 boxes) -- 2026-10-09
- Canary c00 FF -> 6051d4a OK. Then xargs -P29 over the rest: 29/29 OAROLL=OK, done_when rows=0 on the first grade (the tip held still).

## repair e60678 (FLEET aserver 6051d4a -> want 8d73d4a, 30 boxes) -- 2026-10-09
- Canary c00 FF -> 8d73d4a OK; parallel roll 29/29 OK; done_when rows=0 first grade. The claim warned hub c16wsl unreachable (rc=255), but c16 answered seconds later (up 4d, on 8d73d4a): a passing glitch.

## repair d0791c (FLEET aserver 8d73d4a -> want a80896f, 30 boxes) -- 2026-10-09
- Canary c00 FF -> a80896f OK; parallel roll 29/29 OK; done_when rows=0 first grade.

## repair 2557e5 (FLEET aserver a80896f -> want dc7a598, 30 boxes) -- 2026-10-10
- The tip moved to d3d83ea. Canary c00 OK; parallel roll 28/29 OK. c03 failed with OAROLL=FAIL no token: its tserver returns 500 because node.exe fails with "Invalid argument". WSL interop is broken on c03: WSLInterop is registered + enabled, but cmd.exe /c ver also gives Invalid argument. The svc grid shows c03 tserver DOWN.
- Neighbour route: from c03, curl to c02 (10.30.0.231) and c04 (10.30.0.61) on :11435/token/ado gives 200. FLEET_TOKEN_URL=http://10.30.0.231:11435 bin/oa-roll.sh c03 -> OK d3d83ea. done_when rows=0.
- c03 tserver needs a WSL restart (interop) -- separate repair; not done here.

## repair 275191 (FLEET aserver d3d83ea -> want ae56638, 28 boxes) -- 2026-10-10
- Canary c00 FF -> ae56638 OK; parallel roll 27/27 OK (c03 used the c02 token URL; its own tserver is still DOWN, finding 1b20e5). done_when rows=0 first grade.

## repair d8c462 (FLEET aserver ae56638 -> want 5ea4f4e, 26 boxes) -- 2026-10-10
- Canary c00 FF -> 5ea4f4e OK; parallel roll 25/25 OK (c03 via the c02 token). done_when rows=0 first grade.

- 2026-10-10 509829 (c04,cj03,cj07 old:6387951 -> 5ea4f4e): stale snapshot overlapping d8c462 roll; oa-roll.sh on 3 boxes OK (cj03 FF), grade rows=0.

- 2026-10-10 32a0a5 (30 boxes 5ea4f4e -> 960cb83): canary c00 OK, parallel 29 (c03 via c02 token); c16 transient OAROLL=FAIL fetch, retry OK (FF); grade rows=0.

- 2026-10-10 903fd1 (28 boxes 960cb83 -> 1b80919): canary c00 OK, parallel 27 all OK (c03 via c02 token); grade rows=0.

- 2026-10-10 f7be04 (30 boxes 1b80919 -> eda3021): canary c00 OK, parallel 29 all OK (c03 via c02 token); grade rows=0.

- 2026-10-10 6250a3 (cserver, 27 boxes old:1f20f09 want=7f26c73): fleet box-pull.sh via ssh xargs -P14, 27/27 rc=0; svc cserver grade rows=0.

- 2026-10-10 e4fdfe (30 boxes eda3021 -> 37efb06): canary c00 OK, parallel 29 (c03 via c02 token). NEW: c15 OAROLL=FAIL no token -- c15 tserver 500, node.exe "Invalid argument" (same broken WSL interop as c03). c15 (10.30.10.52) cannot reach c02/c04/c00/c10/c17/c07 :11435 (000); only c14 10.30.10.50 answers 200. Re-rolled c15 with FLEET_TOKEN_URL=http://10.30.10.50:11435 -> OK. Grade rows=0. c15 needs WSL restart too (maint first).

- 2026-10-10 3032b0 (29 boxes 37efb06 -> want bae7414; tip already b782cd0): canary c00 OK, parallel 28 all OK (c03 via c02 token, c15 via c14 token); grade rows=0.

- 2026-10-10 ba6a7f (reboot, cj08 relay orphan:1): by claim svc-probe on cj08 printed no "relay orphan pids"; relay=OFF, no relay row -> done_when rows=0. Dead -W leg self-cleared; nothing killed.

## c02 aserver old:bae7414 want=33f3bf2 (repair 20261010T094141Z-dd3ba7, 09:41Z)
- **Symptom:** `aserver=old:bae7414`, while the ctr `officeagent:merge-e1946d1` was healthy. The tree was clean apart from untracked `agents/word-agent-next/`.
- **Cause:** a live session on c02 (`c02_54`, cwd OfficeAgent) pushed bae7414 at 09:13Z. A second push (b782cd0, 33f3bf2, plan 55 prompt and doc edits) then landed on the tip from elsewhere, so c02 ended up 2 behind.
- **Fix:** a token fetch plus `git merge --ff-only`, with no reset, so the live session's checkout is kept. The repo's post-merge hook re-ran yarn install (Python keyring ETIMEDOUT, which is harmless). The result is HEAD 33f3bf2, `/health` healthy, and done_when passing twice.
- **Lesson:** when the box's own session is the pusher, a plain fast-forward is the whole fix. aserver-update.sh (reset --hard) is not needed.

- 2026-10-10 17418c (cserver, 28 boxes old:7f26c73 want=8577d4e): fleet box-pull.sh round 1 (-P14) all OK but tip moved to 50ffca6 mid-task (13 rows old:8577d4e); round 2 (-P28) all rc=0; svc cserver grade rows=0.

## a7a0c4 (reboot) -- c11 ssh=down after Windows host reboot 12:02Z: woken via WMI from c12 (no WinRM)
- c11 (OfficeAI) answered only ping + :135 after reboot; WinRM Stopped -> wsl-wake.sh (WinRM :5985) unusable.
- Recipe (from same-project peer c12, PowerShell): Win32_Service WinRM StartService (did not open :5985);
  Win32_Process Create runs as owner but WITHOUT user hive -> wsl lists no distros. Fix:
  `reg load HKU\<owner-sid> C:\Users\<owner>\NTUSER.DAT` via Win32_Process, then
  `wsl.exe -d Ubuntu -u root -- bash -lc "systemctl start ssh; ..."`.
  Output capture: write to HKLM\SOFTWARE\FleetWake 'out', read via StdRegProv; delete key after.
- Gotcha: distro stops when the WMI-launched wsl.exe exits -> :2200 looked filtered. Hyper-V fw
  (DefaultInbound=Block) already has `fleet-wsl` allow 2200,2222,11434,11435,47390; not the cause.
  Keep a holder alive: `wsl.exe -d Ubuntu -u root -- bash -lc "exec sleep infinity"` (pid 1816 on host).
- Result: ssh c11wsl ok, box-pull 85964af->b3f9db0, svc ssh/pull/cli ok; done_when count 0.
  Left: hive HKU\<sid> stays loaded (unload rv=0 but held) -- clears on owner logon/reboot.
  tserver/wserver/alserver DOWN, aserver old -- outside this task (repair chan will pick up).

## b0bf1c (repair) -- FLEET tserver DOWN c03,c11,c15: two causes, one code fix rolled fleet-wide
- Cause 1 (c03, c11): boot-time /run/WSL/2_interop (and 1_interop -> 2) goes STALE -> every
  /mnt/c/*.exe = `Invalid argument` (EINVAL). Later <pid>_interop sockets still work (`cmd.exe /c echo` = hi).
  36a4afe already retried other sockets, but only on platform_broker_error; EINVAL broke out.
  Fix 657a8f9: bin/ado-token.mjs also retries on /Invalid argument/. Bundle rebuilt (2aa6fbb),
  rolled via fleet-token-install.sh to 30/30 boxes (c03 canary minted). c03 tserver ok.
- Cause 2 (c11, c15): every live socket lands in Windows SESSION 0 (no interactive logon:
  c11 woken by WMI in a7a0c4; c15 has no user terminal) -> WAM `platform_broker_error [Unexpected]`.
  No code fix possible: needs the owner to log on (RDP/console) and open a WSL terminal.
  Workaround for clients: FLEET_TOKEN_URL to a same-project peer (c15 -> c14 10.30.10.50).
- Result: fleet tserver want=657a8f9; svc tserver not-ok = c11,c15 only. Task posted failed (needs human logon).

## d2c274 (repair) -- FLEET tserver old:657a8f9 want=65a74e9 on 29 boxes: hub lag, not a box fault
- Posted 12:41 by svc-reconcile on cj00 whose checkout was 6 behind (archive/tserver.tar.gz still
  65a74e9) right after b0bf1c's bundle 2aa6fbb rolled 657a8f9 to 30/30 -- inverted "old".
- Fix: box-pull on cj00 (-> 4ac9cf0, bundle commit 657a8f9). done_when (graded from c10): 0.
- Lesson: after a tserver/bundle roll, box-pull the HUB first, or the reconciler posts a
  fleet-wide inverse task.

## cj06 aserver old:33f3bf2 want=ae8b0c6 (repair 20261010T142210Z-301986, 14:22Z)
- **Symptom:** `old:33f3bf2`, want ae8b0c6. The ctr `officeagent:merge-3828c54` was up 8 days and healthy (`/health` 200).
- **Cause:** a new tip, not a fault. Plan 55 pushed ae8b0c6 (14:11:49Z, C.3 function index) and 54fc309 (14:14Z, orch flip) about 10 min before the 14:22 sweep. cj06 was 5 behind on the same branch with a clean tree.
- **Fix:** fetched with the fleet token, then `GIT_LFS_SKIP_SMUDGE=1 HUSKY=0 git merge --ff-only`. HEAD is now 54fc309. The ctr was not touched. done_when passed twice.
- **Lesson:** same as c09/c08/c17. A fast-forward is enough.
## 8ba31b (reboot) cj00 relay bulk:3 + rtt:33874 -- 2026-10-10 14:13-14:35Z
- Owner: c00 tmux c00_273_3b81b4 `recipes.sh broadcast c04 officeagent:merge-e1946d1`
  (FLEET_SSH_BOXES=c04,c08,c09,c11,c12). c04 piped ~20 GB `docker save|pigz` to
  m09/m11/m12wsl whose alias is ProxyCommand `ssh -W` via cj00 -> sea CONTROL tunnel
  (3 sshd-sessions ~370 MB each, ~3 MB/sweep).
- Not killed: the legs were rerouted (task dfa0d3) to c13 -> 10.30.5.15x:2200 over the
  direct LAN (same-project peer holding the image). The cj00 sessions dropped to 0 sockets.
- The fan-out caused a transient storm (235/min at 14:22 from relay); it aged out of the 10-min window.
- Regrade 14:35Z: rtt:2613, bulk:0, storm:23 and drop:0 are all ok; done_when=0.
- GAP: bin/ssh-bulk only reroutes 127.0.0.1:2220N or ProxyJump aliases, so a ProxyCommand alias
  with a real IP (m*wsl via cj00) falls back to the control tunnel. cj00 sea-bulk reports
  "active" but has no :2221x listener. Fix candidate: broadcast should push from a same-LAN peer
  (as dfa0d3 did) instead of the m* aliases.

## bae235 (reboot) cj00 relay bulk:1 -- 2026-10-10 16:03-16:12Z
- Mapped (60 A.1): the only growing conn was 127.0.0.1:48334, a sea control-tunnel login accepted
  08:41Z (sshd-session 907252). It forwards to cj08 10.12.0.249:2200, then the cj08 docker-proxy at :2222,
  i.e. officeagent-dev sshd. It carries an interactive tmux attach of cj08_ctx_deveoper (5 clients, autopilot
  copilot repaint output) at ~150 KB/s, ~185 MB total after 7 h.
- It is not a copy, so ssh-bulk does not apply. Same class as hitl 6b3b37 (tmux attach repaint via relay).
- The next sweep showed bulk:0 (the repaint burst ended), with rtt 2212, storm 21 and drop 0 all ok. Nothing killed and
  no sea-tunnel restart; done_when=0.
- Note: long-lived interactive attaches cross the >50 MB lifetime bar, so any repaint burst >=5 MB per sweep flags
  them. Fix candidate: exclude pty sessions in svc-probe, or raise the per-sweep delta for conns older than N hours.

## 03f523 (reboot) cj00 relay bulk:1 + storm:73 -- 2026-10-10 16:33-16:45Z  FAILED (needs owner)
- storm:73@relay came from 3-minute bursts of 127.0.0.1 logins (16:26/16:29/16:32, fan-out legs,
  mostly room-log readers `tac fleet.jsonl`). It stopped after 16:32 and aged out: storm:36 ok at 16:43.
- bulk:1 is the same conn as bae235: cj00 127.0.0.1:48334 -> cj08 10.12.0.249:2200 -> officeagent-dev
  :2222, i.e. sshd pts/7, which started 08:41:40Z (it matches the sshd Accepted line at 08:41:38) and runs
  `tmux attach -t cj08_ctx_deveoper`. That is a 212x53 interactive client with no keyboard input for 56 min,
  repainting the autopilot copilot pane at ~4.6 MB/min (>=5 MB per sweep).
- It does not drain: the pane repaints for as long as copilot works. Not a copy, so ssh-bulk does not apply.
  I did not detach someone's terminal; no sea-tunnel restart (rtt 2213 ok).
- Owner action: detach that client (`docker exec officeagent-dev tmux detach-client -t /dev/pts/7` on cj08),
  or attach via a LAN route instead of the sea relay. Code fix candidate: svc-probe should exempt pty
  sessions or require a larger per-sweep delta for old conns. Same class as hitl 6b3b37.

## 2026-10-10 fa349c -- FLEET aserver old:54fc309 (c00 c04 c06 cj06 cj08)
- Cause: tip moved (skill docs / prompt / script only, no pkg/Dockerfile); no roll ran. Whole fleet behind (22 boxes on b782cd0).
- Fix: bin/oa-roll.sh on 28 boxes -> head ca553ef291 (OAROLL=OK). Token peers: c03<-c02, c11<-c12, c15<-c16 (c14 dark; c14-as-peer timed out silently w/o OAROLL line -- check for OAROLL=OK, not rc).
- Left: c14 dark (needs human logon, task 326510).

## 2026-10-10 73b42e -- cj00 relay bulk:1 (recurrence #3 of 03f523)
- Same owner: 127.0.0.1:48334 = cj08 officeagent-dev pts/7 `tmux attach -t cj08_ctx_deveoper` (544->573 MB in ~4.5 min).
- Waited one sweep: grader ok (per-sweep delta under the 5 MB gate), but the attach is still live -> it will re-trip. hitl 6b3b37 unanswered.
- Durable fix needs owner: detach pts/7, or svc-probe exempts pty sessions from bulk.

## 2026-10-10 c0c1e8 -- FLEET aserver old:b4230e9 (c01 c04 c05 c06), rest old:ca553ef
- Cause: same as fa349c -- tip moved (ctxcore skill/prompt SKILL.md + caseset script; no pkg/Dockerfile), no roll ran.
- Fix: oa-roll on 29 boxes (xargs -P8; token peers c03<-c02, c11<-c12, c15<-c16) -> all OAROLL=OK at e604468/cd1d86e (tip moved mid-roll). Regrade: only c14 `?` (dark, task 326510).
- Recurs on every tip move: the fleet has no auto-roll for aserver; svc-reconcile catches it within one sweep.

## 2026-10-11 205b56 -- FLEET aserver old:cd1d86e (15 boxes), rest old:e604468/5ae6973
- Cause: same unrolled tip move (ctxcore-officejs.js prompt script + 55 docs; no pkg/Dockerfile).
- Fix: oa-roll on 29 boxes -> all OAROLL=OK head=97af467. Only c14 `?` (dark, task 326510).
- 4th recurrence in ~24h: an aserver auto-roll on tip move (svc-reconcile -> oa-roll for doc/prompt-only diffs) would remove this task class.

## 2026-10-11 db52ed -- FLEET aserver old:97af467 (29 boxes)
- Cause: plan 93 C landed OA 0d955e7 (xlsx-sheet big-table gate) and its worker rolled only c00 c02 c04 c06 c08 c17 (its bench boxes); rest of fleet not rolled.
- Fix: oa-roll on the remaining 24 boxes -> all OAROLL=OK head=0d955e7. Only c14 `?` (dark, task 326510).
- Note: plan-driven OA commits should end with a fleet oa-roll (or svc-reconcile auto-roll) -- 5th recurrence.

## 2026-10-11 3e5308 -- FLEET aserver old:0d955e7 (29 boxes)
- Cause: plan 93 follow-up OA 7df82a1 (ctxcore-officejs.js + bigtable93 test) rolled only to c05; no fleet roll.
- Fix: oa-roll on 29 boxes -> all OAROLL=OK head=7df82a1. Only c14 `?` (dark, task 326510). 6th recurrence.

## 2026-10-11 4bb8d7 -- cj00 relay storm:63@relay
- Relay (127.0.0.1, sea tunnel) root logins per min: steady 2-6, bursts every 5 min (12:02 18, 12:07 63, 12:12 18), same RSA key tfMXq7..; one 63-login minute tripped the 60 limit. Same shape as 03f523 (sea-side room/svc readers fanning out over the relay).
- Waited one window: storm:18 ok, rtt/drop/orphan ok; no tunnel restart. Recurs if a sea fan-out lands >60 in one minute -- caller should reuse a ControlMaster.

## 2026-10-11 eb0587 -- cj00 relay storm:64@relay (2nd today, = 58 G.10/G.11 shape)
- 13:39Z: 64 relayed root@127.0.0.1 logins, key tfMXq7.. (on cj00 authorized_keys with no comment); 44 of them in two spikes at 13:39:03 (19) and 13:39:13 (25), baseline 1-9/min. Bursts recur roughly every 5 min, with a big one about every 30 min (12:07 63, 13:39 64).
- Rooms 13:38-13:39: only c05_67_idle passes and an auto-rescue issue echo at 13:39:31, AFTER the burst, so not the cause. Caller NOT named (G.10 GAP: per-box -R tag, plan 60 B.2).
- Waited the window: storm:7 ok, rtt/drop/orphan ok; no tunnel restart. Cheap next step: give the tfMXq7 key a comment per box, or log the -W origin on sea, so the caller can be named.

## 2026-10-11 6b2301 -- cj10 relay orphan:1
- By claim (+2 min) the orphan leg was gone: svc-probe printed no `relay orphan pids`, and cj10 now reports relay=OFF (no live -W legs), so the grader shows no relay row. Nothing killed, no tunnel restart (58 G.6).

## 2026-10-11 reboot 69447c -- cj11 ssh:down (FAILED, needs human)
- cj11wsl 10.12.0.250:2200 times out from c10/cj07/cj10/m08; ping 100% loss.
- `bin/wsl-wake.sh cj11` via m08wsl: STILL DARK after 120s. m08 WinRM also fails to cj10 (up) -> m08 is not a valid wake peer for 10.12.
- From same-subnet peers cj07/cj10: Test-NetConnection 10.12.0.250:5985 = False; Invoke-Command fails.
  => the Windows host (Cloud PC CPC-bazho-USKMO) is down/disconnected, not just WSL. Needs a human to start/log on to the Cloud PC (windows365.microsoft.com).

## 2026-10-12 repair 94ed35 -- FLEET pane:MISSING on 18 boxes (DONE)
- ONE cause = probe bug: bin/heartbeat.sh (94 A.1) checked wwwrootsdx/pane/oagent-chat.js, but
  build.sh emits the pane at the repo ROOT; pane/ exists only as a release-artifact leftover
  (c03/c05...).  Fix: probe root first, then pane/ (same order as service pane-root.js).
- Real drift unmasked: cj07-cj10 root oagent-chat.js was a 10-08 build without __oagentWsPort (noport).
  `build.sh` there wipes *.js FIRST and only then refuses stowaways -> a stale gitignored
  RELEASE.json (10-01 make-release leftover) aborted it and left the pane EMPTY (cj07, ~5 min).
  Fix: mv RELEASE.json /tmp/wwwrootsdx.RELEASE.json.<ts>; ./build.sh -> BUILD_OK, port present.
- :trap: wwwrootsdx build.sh should run the stowaway check BEFORE the wipe (upstream follow-up).

## 2026-10-12 repair f490ad -- FLEET repo_ssg_agent 4522a5f on c03,cj06,cj08 (DONE, self-healed)
- Snapshot lag: by claim time (05:08Z) all three were at b48397e == @{u}, clean, 0/0 ahead/behind
  (box-pull caught up after the tip moved). No action; done_when passes.

## 2026-10-12 repair 5edb23 -- FLEET repo_ssg_agent 6159b13 on c10,c13,c15,c16 (DONE, self-healed)
- Same snapshot lag as f490ad: at 05:11Z all four at b48397e == @{u}, 0/0. No action.
- Note: svc-reconcile posts per-sha drift groups at a tip move; box-pull closes them within minutes.

## 2026-10-12 repair 99ed5b -- FLEET pane:MISSING x17 re-post (DONE)
- Re-post of 94ed35 at 05:12Z: svc-reconcile on cj00 ran its own heartbeat.sh, still 2 commits
  behind (no 50411c79).  box-pull 05:18Z brought cj00 to 3087ddd9 (has fix).  done_when passes from c10.
- Overlap: a5b8a928 (94 B.1) independently makes box-pull fill pane/ too; both fixes compatible
  (probe accepts root OR pane/).

## 2026-10-12 repair e6dd38 -- FLEET repo_cluster +d1 on c01,c16,cj00 (FAILED: not ours to clean)
- Not one cause: c16 already clean (a213222 ok).  The "+d1" on the other two is foreign WIP:
  - c01: .github/skills/askbench/out/questions.jsonl +3 rows, root-owned, rewritten 05:19Z by an
    askbench run (tracked OUTPUT file -> any ask-pick run dirties the tree; should be gitignored or
    written elsewhere).
  - cj00: .github/skills/prg/jstwin.js -- unpushed 84 J.2 refactor (exports run() for ask-js.js judge).
    Mtime 05:20Z = box-pull autostash re-apply, the edit is older.  Owner = 84 J session.
- Left both untouched (never revert/commit another session's work).  Owner action: 84 J commits or
  stashes jstwin.js; askbench owner moves out/questions.jsonl out of the tracked tree.

## 2026-10-12 repair de308b -- c10 repo_officeagent 7d93f8d+d1 (DONE)
- Dirt = yarn.lock only (+1722/-30, mtime 11:27Z): `yarn install` churn on a box that already
  equals @{u}.  Same class oa-roll.sh step 2/82 discards.  Fix: git checkout -- yarn.lock
  (no stash: lockfile churn is regenerable, not work).  Heartbeat ok.

## 2026-10-12 reboot 3d1ee3 -- c11 ssh:down (FAILED, human: hitl b2bf53)
- c11 10.30.5.156 (CPC-bazho-X9H3A): ping 100% loss; 2200/22/5985/3389 closed from c10; m08 (same
  10.30 subnet) gets "No route to host"; direct Invoke-Command from m08 -> WinRM cannot complete.
  => the Windows host itself is down/unreachable, not WSL.  Matches 58 G.53 (no Windows logon on c11).
- :trap: wsl-wake.sh prints "VM started" / "starting sshd" unconditionally (Invoke-Command output and
  rc go to /dev/null); only its final port grade is truthful.  Do not read those lines as success.

## 2026-10-12 reboot f0da07 -- cj03 ssh:down (FAILED, human)
- cj03 10.12.0.243 (CPC-bazho-O8YT8): ping lost; 2200/5985/3389 closed from c10 and from same-subnet
  cj07 (Test-NetConnection 5985 False).  wsl-wake.sh via cj07wsl -> STILL DARK.
  => Windows host down/disconnected (same class as cj11 69447c, c11 3d1ee3).  Needs a human to
  start/log on to the Cloud PC.  New hitl posted.

## 2026-10-12 repair abfb30 -- FLEET aserver old:f8e3028 -> 682f8a3 x22 (DONE)
- Tip move (7th recurrence).  oa-roll.sh on 22 boxes: all OAROLL=OK head=682f8a3 in 5s each
  (already pulled by box-pull / plan 93 worker; roll just restarted).  svc aserver 0 bad.

## 2026-10-12 repair 4d6e47 -- FLEET cserver old:50ffca6 -> 9eab876 x21 (DONE)
- Ran the task's own recipe: box-pull.sh on 21 boxes in parallel (-P8), all rc=0; svc cserver 0 bad.

## 2026-10-12 repair f534f7 -- FLEET cserver old:9eab876 -> a6476eb x23 (DONE)
- 20 min after 4d6e47, next cluster tip.  box-pull.sh on 23 boxes, all rc=0; svc cserver 0 bad.

## 2026-10-12 17:48Z bc1796 -- FLEET relay:orphan:1 on c05,c07,c08 (self-healed)
- Probe: bin/svc-probe.sh `orphan:N` = `ssh -W` ProxyJump legs, ppid 1, >600 s, stdin pipe held by nobody (dead mux master).
- At claim: svc-probe on c05/c07/c08 -> `relay=OFF|-` (0 orphans); recipes svc relay rows non-ok = 0.
- Likely cause: transient -- legs left when hub ssh (c00wsl/c16wsl banner timeouts at 17:3xZ) dropped their masters, then reaped/exited. No roll needed; nothing killed.

## 2026-10-12 17:55Z 27ad14 -- c13 ssh down (failed, needs human)
- c13 10.30.5.157: ping OK (2 ms), but 22/2200/5985/3389 all closed from c10 AND same-subnet c12.
- wsl-wake via m08wsl and via c12wsl: "STILL DARK after 120s" (WinRM 5985 closed => wake cannot reach the host).
- Same signature as c11 (hitl b2bf53): Windows up but no session/WinRM -> human logon / start WSL on c13.

## c1782d (repair) -- c10 dark (ssh c10wsl banner timeout), self-cleared; no reboot
- 14:13Z: `ssh c10wsl` = banner-exchange timeout. From c09: no ping, :22/:2200/:2222/:135/:3389/:5985 closed;
  from cj00: :135 open, :5985 closed. c11 + c10c also timed out at the same moment, so the problem was the path/partition, not just c10.
- wsl-wake.sh c10 (via m08wsl) printed STILL DARK. fleet-wake.sh from c05 could not mint an ARM token; from helix: POWER=Running, UP on 2200.
- 14:23Z: ssh c10wsl ok (uptime 7:42, so no reboot); svc -b c10: ssh/pull/cli ok, no DOWN. No change on the box.
- Lesson: a short dark spell that hits several boxes at once (c10, c10c, c11) is the network, not the box. Read power from helix, re-probe, and only then wake.

## 5ac946 (repair) -- cj07 bin2md WSL 35ed699 != officeagent-on f6ce644
- WSL /usr/local/bin/bin2md = 35ed6996 (core.PIN 8d994dc1, 9d7e5d1 portable). The /usr/local/share/core bundle was still the old PIN (5f575508), so `core-install.sh --check` said FAIL miss=b2m-sha.
  Ran `bin/core-install.sh` and got CORE=ok b2m=35ed6996.
- officeagent-on: /usr/local/bin/bin2md had been rewritten at 14:15Z with f6ce644 (not pinned). The image merge-e1946d1 bakes a94ad3f.
  Backed it up to the container's /tmp/bin2md.f6ce644.bak, then `docker cp` the WSL binary in: sha 35ed699, `--version` bin2md/2.
- heartbeat -b cj07: bin2md 35ed699 35ed699 ok. officeagent-dev was not touched (f6ce644; heartbeat does not check it).
- Note: a container restart goes back to the image's a94ad3f. Roll the image to bake 35ed699.

## 2026-10-17 18:04Z 7de25e -- FLEET aserver old:9118f96 want=8782e6f on cj01,cj02,cj03,cj11 (self-healed)
- At claim: `recipes.sh svc -b cj01,cj02,cj03,cj11` -> PROBLEM 0/4, A 8782e6f 4/4; --tsv aserver non-ok rows = 0 (done_when passes).
- Likely cause: the reconcile sweep at 17:52Z raced an in-flight aserver roll to 8782e6f on the cj boxes; finished before claim. No roll needed.
- Separate: --tsv still shows tserver old:657a8f9 want=07b844a on all 4 cj boxes (not this task's cell; default table grades T 4/4).
