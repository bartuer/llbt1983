# wave 3 board -- plans 81 82 84 (cluster, room `commits`) + OA 53 54 (room `dev`)

ORCH = c05_67_idle (wave-orch.md R1). Status 2026-10-08T12:15Z. One row = one room task.
Task ids are posted 11:41Z (prefix 20261008T1141..Z-). A cross-room dep is in the body ("needs X in dev"),
because `--deps` resolves only inside one room.

## 0. Already done in code, plan box not flipped (doc-only, in task S1/S2)
- 84 L.1-L.8: 0704ca3 2bbd7ae 78a45af 5ea3138 (task ef4fa8 done).  84 E: accepted.
- 82 D (7f1d0e), M (cb6480 fb7fc1e), V3 fall-back-to-data (f6cf9d, OA 067385d3dc).
- 53 V3.1/V3.2: OA 5fab8f0f78 (jest 115/115).  The room still shows 1ea7a9 as open: the dispatcher posted reopen at 09:02:24, before cj06 posted done at 09:09:24.

## 1. Lanes and order (smallest dependency chains)
Upstream (cluster, `commits`, island main, wsl):
| id | wi | work | deps |
|----|----|------|------|
| S1 762509 | 84/L+82 | flip 84 L.1-8/E and 82 D/M/V3.1 boxes, Goal status lines | - |
| U1 26e06f | 84/L | L.9 twin check (ops84, model-free) + L.10 replay gold250/hold250 + h4.28 | - |
| U2 42230e DONE e7bf31aa | 84/J | J.1 ops84 js twins + jstwin.js; start from branch wip/84-j1-draft (6b03a39, 16/16, unreviewed) | - |
| -- | 84/V3 | 983acf (claimed c10) | - |
| U3 790bee | 84/J | J.2 producer + J.3 fix loop/minimize | U2 |
| U4 65ea21 | 84/J | J.4 data=value -> expression commit | U3, 983acf |
| -- | 81/V3 | af92d5: verify-only coverage table | 983acf |
| U5 ed167f | 84/J | J.5 G7 gate + replay; post shas to dev | U4, U1 |
| -- | 84/A | topic 2d3e53 (A.2 f84-carry rerun, A.3 PIN bump): stays in topic, author cj07 | - |
| -- | 84/D | D.3 HALT (human) | - |

Downstream (OA, `dev`, island odsp wsl + Excel -- c02/c03 are clean on the branch and have Excel):
| id | wi | work | deps |
|----|----|------|------|
| D1 d8b374 DONE OA eb6d848975 | 54/I | I.1 pack, I.2 one work sheet, I.4 target sheet, I.5 routing, I.6 sliced save (replaces 20ae5c) | - |
| D2 aca1d5 | 54/V3 | V3.1 renderer, V3.2 names, V3.3 merge+ledger, V3.4 jest ops84 (replaces e3ab05) | - |
| D3 e74aa4 DONE 11:49Z | 53/J | J.1 jsBaselineJs + J.2 jest on ops84 | U2 (text) |
| D4 b92c22 | 54/J | J.1 js baseline + J.2 upgrade rule (jest) | D2, D3 |
| D5 1d86fe | 54/live | H.5 + V3.5 + J.3 live h4.28 r2 off vs onx | D1, D4; U5 + 983acf (text) |
| D6 c87a24 | 54/Z | joint Z: 54 Z.1 = 82 Z.1 = 84 Z.1, one onx iter, G5 gate, then flip Goals | D5 |

Superseded and not re-posted: 54 I.3 and I.7 (covered by V3). 84 C.4 (conditional, not needed).
Stale and must not be claimed: dev 938839 (old 54/Z, deps met but its inputs are unchanged since the FAIL at cdc4b91)
and commits a053ab (82/Z, failed). Both are replaced by D6.

## 2. Rules for workers
- git pull first. Do only your row. Post done with the sha. Edit the plan doc only for your own boxes.
- If a row in this board conflicts with the plan text, the plan wins. Post a finding to ORCH.

## 3. Withdraw review (11:47Z): what was kept from the 5 stale tasks
| stale | author | kept in | content carried over |
|-------|--------|---------|----------------------|
| 20ae5c 54 I | cj03_ctx_stream | D1 d8b374, D5 1d86fe | I.1/2/4/5/6 -> D1; I.3 -> D2 (superseded by V3); I.7 rerun + gate (scripts med<=2 max<=6, wall < off 2839 s, PASS > 17/28) -> D5; never raise CHUNK_CHARS/60 s (D1) -> all rows |
| e3ab05 54 V3 | cj03_ctx_stream | D2 aca1d5, D5 1d86fe | renderer, merge data=ref in ONE script, ledger skip, R6 values fallback (no twin / #NAME? / src changed / >8192) -> D2; V3.5 live -> D5 |
| 1ea7a9 53 V3.1 | cj03_ctx_stream | done (OA 5fab8f0f78) | nothing left; author posts done --ref 5fab8f0f78 |
| 938839 54 Z | c10_ctx_console | D6 c87a24 | G5 gate + Z.2 flip A-H boxes + post in cih + askbench-eval sha |
| a053ab 82 Z | c10_ctx_console | D6 c87a24 | 82 Z gate: pass >= 81 Z with stream 0 times, 82 set 0 limit hits, rows_written==rows_total, CD#169/#170/#123 >= off; its last fail cause (wserver save >60 s) is fixed by D1 I.6 |

## 4. Added 11:58Z (ORCH, decisions already made by human)
| lane | task (commits) | content | deps |
|------|----------------|---------|------|
| U6 | be9731 DONE 8b4db75 (boxes need core-install --force) | 84 A.2 rerun f84-carry 4/4 + A.3 PIN bump (human 06:18 "84/A rerun"; B.0 landed 6879ad1) | none |
| U7 | 7fef21 DONE ba282f3 (claimed 11:59 before the 12:00 withdraw; refs 5/5, no code change; C.4 skipped) | 84 C.1 was judged superseded by v3/v3.1 (formula rendered from op{} over names, not carried source f); C.2/C.3 kept; C.4 dropped | - |
Settled, no action: 81/E accepted 06:18 (C.9 wide-first, 224/250); 84 K.4 done by D12 UNION 225/218, K.4b done 975cf290.

## 5. Tick 12:15Z
- Done since 12:00: U6 84 A.2+A.3 (8b4db75), U7 84 C.1 (ba282f3), D1 54 I.1/2/4/5/6 (OA eb6d848975).
- Moving: U1 26e06f (cj01), U3 790bee (cj00), 81/V3 af92d5 (c10), D2 aca1d5 (c00), 54 ROOT 75f5c7 (cj03).
- Waiting on real deps: U4 <- U3; U5 <- U4+U1; D4 <- D2; D5 <- D4; D6 <- D5.
- Stale, closed by the human's manual clean: commits a053ab; dev 938839 20ae5c 1ea7a9 e3ab05;
  topic 2d3e53 (84/A, now done by U6) 76d4d9 01c0ef and the 75 series. The 12:14Z hub logs do not show these closes yet.

## cleanup 2026-10-08T12:40Z (c10, user ask: remove stale / excuse deps / blocked)
Plan wins over board.  Doc fixes: 84 (A,B,C,E,K DONE headers; C.4 dropped; D.3 waits on the human hold only;
L.9 -> V3.5 (met by J.1), L.10 -> V3.6 (one replay); J.5 needs J.3+J.4 only), 81 (G6 = V3.1 metric op.kind!=rows;
V3.1 deps met), 82 (Z = D6), OA 54 (I.3/I.7 superseded, V3.4/V3.5/J.1 waits met).

Stale room tasks -- only the AUTHOR can close (`room -c <ch> post failed "withdraw: superseded by X" --reply-to ID`):
| chan    | id     | author           | why stale                                   |
|---------|--------|------------------|---------------------------------------------|
| dev     | 20ae5c | cj03_ctx_stream  | 54 I -> D1 d8b374 done                      |
| dev     | 1ea7a9 | cj03_ctx_stream  | 53 V3 done OA 5fab8f0f78                    |
| dev     | e3ab05 | cj03_ctx_stream  | 54 V3 -> D2 aca1d5                          |
| dev     | 938839 | (failed)         | 54/Z -> D6 c87a24                           |
| commits | a053ab | (failed)         | 82/Z -> D6 c87a24                           |
| topic   | 2d3e53 | cj07_chihc_debug | 84/A done (commits be9731, 8b4db75)         |
| topic   | 76d4d9 | cj07_chihc_debug | 84/Z -> D6 c87a24                           |

Real chains left (no excuse deps): commits 790bee(J.2/J.3) -> 65ea21(J.4) -> ed167f(J.5); 26e06f(U1 = 84 V3.6 replay);
dev aca1d5(D2) -> b92c22(D4) -> 1d86fe(D5) -> c87a24(D6).  Text dep "983acf" in 65ea21/1d86fe is met (done f995556).

## 6. Tick 12:35Z (after manual clean)

- U3 790bee: cj00 passed (model proxy unreachable) -> **c12_67_idle** claimed 12:30.
- 81/V3 af92d5: c10 passed (needs askbench-eval iter4) -> **cj04_81_af92d5** claimed 12:25.
- U1 26e06f cj01 busy; D2 aca1d5 c00 busy (lost uncommitted work to a `reset --hard`, redoing).
- Manual clean landed: dev 1ea7a9 done; e3ab05, 20ae5c, 2d3e53, 76d4d9 closed.
- Plan fixes by workers: conflict markers 7bdcc92; 84 V3 :order: 1472b65; 82 V3.2 :needs 1a73ffd;
  OA 792560e (54 G2/G4) + 5a295d60cca (54 V3 :order:).
- D5 1d86fe: only its J.3 part waits for U5 ed167f; V3.5 can start once D2+D4 are done (cj06).
- Real chains only: U3->U4->U5 (+U1); D2->D4->D5->D6.  No 54<->84 cycle (cj00 cross-check).
- Stuck until `room clean` (repair 67d138, c00_cli_fix): commits a053ab, dev 938839, dev 75f5c7
  (duplicate of 54 ROOT 4ef3e6), topic plan-75 failed series + 01c0ef.  They no longer gate
  live work: D6 c87a24 was posted without deps on them.

## 7. Audit 2026-10-08T12:49Z (cj01, user: check vs 54/81/82/84, remove stale / excuse deps / blocked)
Room vs plan after bf388da (84) + OA 592b2361454 (54).  Plan wins; room deps are frozen at post time, so the
ORCH (author c05_67_idle) must withdraw + re-post without the dead dep:
| task       | room blocked=  | plan now                                     | fix                                  |
|------------|----------------|----------------------------------------------|--------------------------------------|
| U4 65ea21  | 790bee (U3)    | 84 J.4 :needs: J.1 only (parallel to J.2)    | re-post with no deps                 |
| D4 b92c22  | aca1d5 (D2)    | 54 J.1 :needs: 53 J.1 only (done 492a6ec2785) | re-post with no deps                |
| U5 ed167f  | 65ea21, 26e06f | 84 J.5 :needs: J.3, J.4 (+ V3.6 replay = U1)  | keep (26e06f done by cj01 now)      |
| D5 1d86fe  | b92c22 (+text U5) | 54 V3.5 needs V3.4 only; J.3b needs 84 J.2 | split: V3.5 live now after D2; J.3b after U3 |
Stale-task table above: 20ae5c/1ea7a9/e3ab05/2d3e53/76d4d9 are closed (verified 12:45Z); a053ab/938839 failed (inert).
Left for `room clean`: dev 75f5c7 (duplicate 54 ROOT), commits 2203e8 split leftover.
84 V3.4 h4 numbers (cj01): see 84 V3.4 :status: -- max gate red on 2043 (18), data=ref 0 because the harness had no
PRG_ASK_WORKBOOK (ref needs the open workbook); 21/38 commits are single-xlsx-input = ref-eligible upper bound 55%.

## 7. Tick 12:57Z

- DONE: U1 26e06f (cj01; Excel arm 8/8, sqlite 16/16, V3 OFF/ON replay); 81/V3 af92d5 (cj04, 3dfce27:
  op!=rows 1.4-3.7% RED vs 80% -> 81 L.8; sqlset no loss); repair 67d138 `room clean` (c00_cli_fix b2d694f).
- Excuse deps removed per plans bf388da / OA 592b2361454 (author withdraw + re-post, plan wins):
  | lane | old | new | deps now |
  |---|---|---|---|
  | U4 84 J.4 | 65ea21 | 8ecee2 | none (J.1 done) -- parallel to U3 |
  | U5 84 J.5 | ed167f | 7268b8 | U3 790bee + U4 8ecee2 |
  | D4 54 J.1/J.2 | b92c22 | a3b580 | none (53 J.1 done) -- parallel to D2 |
  | D5 54 live | 1d86fe | 514940 | D2 aca1d5 + D4; J.3 part waits U3 (not U5) |
  | D6 joint Z | c87a24 | 96dbec | D5 514940 |
- Cross-room: U3 790bee done -> ack D5 claimant (J.3 part).  U5 no longer gates dev.
- `room clean` b2d694f is on origin/main, not master: master clients still show 10 cleaned tasks as
  failed until it lands (asked c00_cli_fix).  They gate nothing live.

## 8. Tick 13:15Z

- DONE: U3 790bee 84 J.2+J.3 (c12, 4f39a17: assert-commits 169/169, real agent js 21/21 round 1);
  dev D4 a3b580 54 J.1+J.2 (c01, OA ff28035f4b: jest jstwin 19/19, ctxcore 149/149).
- Claimed: U4 8ecee2 (cj01, busy); D2 aca1d5 (c00, busy); new commits task 174a43 84 V3.7 commits
  budget (posted by c02, claimed by c01 -- not a wave3 lane, tracked here only).
- Open: U5 7268b8 waits U4 only now; D5 514940 waits D2 only (D4 done; its J.3 part's U3 dep is met);
  D6 96dbec waits D5.
- Cross-room U3 -> D5 J.3 met; D5 not yet claimed, so nobody to ack -- its body says `room wait --final`.
- room clean is on master afd512d; remote main restored at b2d694f and left untouched (user order).

## 9. Tick 13:40Z (first tick drawn by `room clean --report`, 159af35)

```
room -c commits,dev,topic clean 81,82,84@159af35 53,54@OA --report --dry-run
== commits  open=0 claimed=2 done=17 closed=7 split=1   DEAD 0
  THREAD 84/J: (U3 790bee done(c12 4f39a17) + U4 8ecee2 done(cj01 fbc7733)) -> U5 7268b8 claimed(cj02)
  THREAD 84/V3: U6 174a43 claimed(c01)
== dev      open=2 claimed=1 done=16 closed=17 split=1  DEAD 0
  THREAD 54/Z: (D2 aca1d5 claimed(c00) + D4 a3b580 done(c01 ff28035)) -> D5 514940 open -> D6 96dbec open
  EDGE [commits] U3 790bee done ==> D5 514940 (J.3 part)
== topic    open=0 claimed=0 done=49 closed=30 split=3  DEAD 0
```
- DONE: U4 8ecee2 84 J.4 data=value (cj01, fbc7733).  U5 7268b8 claimed by cj02 (both deps met).
- Repair b0e750 `room clean --report` done (159af35, test bin/room-clean-report.test.py 10/10).

## 10. Tick 14:00Z (`room clean` real run, plans 81/82/84@0388ab4 + OA 53/54@ff28035: 0 closed, DEAD 0)

```
commits  84/J:  (U3 done c12 4f39a17 + U4 done cj01 fbc7733) -> U5 7268b8 claimed(cj02)
         84/V3: U6 174a43 claimed(c01)
dev      54/Z:  (D2 aca1d5 done(c00 d5e23bb) + D4 done(c01 ff28035)) -> D5 514940 claimed(c03) -> D6 96dbec open
         EDGE commits U3 done ==> dev D5 (J.3 part met; c03 acked --to)
topic    nothing open
```
- DONE: D2 aca1d5 54 V3.1-V3.4 (c00, OA d5e23bb).  D5 514940 claimed by c03_67_idle.

## 11. Tick 14:20Z

```
commits  84/J:  (U3 done c12 4f39a17 + U4 done cj01 fbc7733) -> U5 7268b8 DONE (cj02 b58da7e, G7 met)
         84/V3: U6 174a43 claimed(c01, BUSY: asserts 175/0, rerun)
dev      54:    (D2 done + D4 done) -> D5 514940 claimed(c03, working) -> D6 96dbec open (blocked on D5)
         EDGE commits U3 done, U5 done ==> dev D5 (both acked --to c03)
topic    nothing open
```
- [X] U5 7268b8 84 J.5: G7 met. UNION 225/218 with 0 lost; js twins 989/990 (non-batch 99.4%), cihc-24 addr_recall 0.986. Caveat: 249 batch ref commits carry no js (73.5% if counted).
- Critical path is now D5 (c03), then D6 (joint Z).

## 12. Tick 14:42Z

```
commits  all lanes done: U3 4f39a17, U4 fbc7733, U5 b58da7e, U6 7c4f84d
dev      54: (D2 done + D4 done) -> D5 514940 claimed(c03, working) -> D6 96dbec open (blocked on D5)
topic    nothing open
```
- [X] U6 174a43 84 V3.7 + V3.4 green (c01 7c4f84d). Families per ask: median 1, max 3. data=ref is 36% of families and 28% of picks, under the 80% target because value picks read csv/docx/other xlsx. assert-commits 175/0.
- The commits room is drained. Wave 3 is now only D5 (c03), then D6 (joint Z over 54/82/84).

## 13. Tick 15:03Z -- D5 failed, chain re-posted

D5 r2 failed at 14:46Z (c03). Evidence: OA 54.h4-baseline.md H.4 r2 @dd264baab40, J.3a jest 26fd920.
- onx scored 14/28 and off 3/28. onx scripts: median 5, max 11, against a gate of median <=2, max <=6. Wall time: onx 7223 s, off 3016 s.
- Cause: on the live asks the producer gave js twins 0/0, and the V3 commits path ran on only 6/28 asks (the over-budget ones).
  That made the J.3 rungs all values, and no n_ names exist. The bench boxes were at cluster c87a2d5, which already has J.2 (4f39a17).
  The code was not missing; the route was too narrow.

```
commits  U7 3180e2 open  84 V3.8(proposed): V3 path on every committing ask when PRG_ASK_COMMITS_V3=1 (+ js twins)
           ==> (EDGE, body) dev D5r
dev      D5r 7f094a open (waits commits U7 --final) -> D6r 93588a open (deps D5r)
         D5 514940 closed (replaced by D5r), D6 96dbec closed (replaced by D6r; its dep had failed)
topic    nothing open
```
c09 pinged to accept the V3.8 wording in plan 84. c03 acked.

## 14. Tick 16:28Z -- U7 done, rerun held for fixes

U7 is done: df01a9 (c01). It shipped the V3.8 batch js twins, and h4.28 now has V3 on commits.json for 26/28.
h4r3 was killed under the user ruling "skip current run, focus on all fix, then rerun".
- The RCA is in fix.archive/h4r3-onx-fail-rca.md (ce3c182). Bucket A (layout/shape ignored) is the largest at 5 cases.
- Plan 81 Phase L tracks bucket A (8b57351, G8, D-L1).

```
commits  94187e claimed c01_81_94187e (81 K.2-K.7) -> f05ef5 open (K.8 rerun h4r2fix, deps 94187e)
         U7 3180e2 DONE df01a9
         Phase L: not posted yet (waits user OK; deps 94187e)
dev      D5r 7f094a reopened after c03 failed 800ef7 (SIGTERM). HELD until 94187e + f05ef5 (+ L if posted)
         D6r 93588a open (deps D5r)
topic    nothing open
```

## 15. Tick 16:49Z -- order: K.2-K.7 -> L -> K.8 (failed only) -> D6r2
User: "L after K.2-K.7, then K.8 + D6r rerun"; rerun only the failed cases.
```
commits  94187e claimed (K.2-K.7) -> L f7ae5d (81 Phase L) -> K.8 5aca09 (11 h4r3 non-pass, tag h4r3fix)
dev      D6r2 c77525 (waits K.8 --final)
closed   f05ef5 (-> 5aca09), D5r 7f094a (-> 5aca09), D6r 93588a (-> c77525)
```

## 16. Tick 16:51Z -- 81 K.2-K.7 DONE, Phase L claimed
```
commits  94187e DONE 96c3996 (K.2-K.7 [X]: no-db corpus ok, find -L, no exit 5, tokens-only mode, token stream beside SQL)
         L f7ae5d CLAIMED c03_81_f7ae5d -> K.8 5aca09 open (deps L)
dev      D6r2 c77525 open (waits K.8 --final)
topic    audit 6fc2feb: 81 G6 80% :interrupt: open (human)
```

## 17. Tick 17:35Z (exec_plan dev + commits)
- commits: L f7ae5d claimed c03 (busy); K.8 5aca09 open (deps L).  82 V3.2 [X] (OA 46da884d4b jest 5/5, 0e131c9).  NEW 82 V3.3 da812c open (model-free jest).
- dev: D6r2 c77525 CLOSED held -- room deps are per-room, so it would dispatch before K.8 (cj03 finding).  ORCH reposts D6r2 when K.8 posts done.
- 54: V3.1-V3.4 [X]; V3.5 / J.3b live were folded into D5r and are now covered by K.8 -> D6r2.  53 G4/G5 close from D6r2.

## 18. Tick 18:55Z
- commits: L f7ae5d DONE c03 (2e9455e).  ORCH verify: ask-shape 36/0, b4-recalc 11/0, ask-plan-shape 13/3 (was 12/4 at 96c3996: no regression, +1);
  L.8 replay 443/500 == base, 0pp.  L.1-L.8 [X].  The prg side is done; the writer side L.3w is still open.
- dev: NEW L.3w de9666 (OA writer writes answer.shape verbatim; c09 asked).  commits K.8 5aca09 CLOSED held (it would rerun without the writer fix); ORCH reposts K.8 when L.3w is done, then D6r2.
- 82 V3.3 da812c still unclaimed (nudged 18:13).
- Order now: L.3w -> K.8 -> D6r2.

## 19. Tick 19:17Z
- Two tasks were posted with repo OfficeAgent@main, but boxes check out dki_research/excel_agent_ghcp_container, so the gate passed them (c02, c03: branch!=main).
  Reposted: dev L.3w 02911c, commits 82 V3.3 f2768e (old de9666 / da812c closed replaced).  D6r2 repost will use the same branch.

## 20. Tick 19:42Z
- dev: L.3w 02911c DONE c03_67_idle (OA e1e513befc), ORCH verify jest ctxcore-* 179/179.  Phase L complete (prg + writer).
- commits: K.8 reposted 5db7c8 (odsp, wsl+wserver; cluster a0a0d9b + OA e1e513befc).  82 V3.3 f2768e still open.
- Next: K.8 done -> D6r2 repost in dev (OA branch dki_research/excel_agent_ghcp_container).

## 21. Tick 20:02Z
- commits: K.8 5db7c8 claimed c01_81_5db7c8 at 19:41 (busy).  82 V3.3 f2768e still open (nudged again).
- dev: idle; D6r2 waits on K.8.

## 22. Tick 20:45Z
- commits: K.8 5db7c8 DONE c01 (ran on c05): h4r3fix 1P/7F/3E vs h4r3 0/6/5.  Fixed D (corpus) + C (timeouts); rg/jq 27/27.
  Still open: A (6/7 FAILs, precise=wide, writer ignores answer.shape), B (settle 2061/9072), E (finbench grader).  81 K.8/L.9 [X] (e2ea0a3); G7/G8 not met.
- dev: D6r2 reposted 20261008T204506Z-fe2fe7 (OA branch dki_research/excel_agent_ghcp_container).
- 82 V3.3 f2768e still open.

## 23. Tick 21:33Z
- commits: 82 V3.3 f2768e DONE by c05 ORCH: OA 213c453471 jest 15/15; 82 V3.3 [X] (6815a56).  Commits room now has no open work.
- dev: D6r2 fe2fe7: c02_54_7f094a passed (gate: wwwrootsdx pane lacks cbb22b7, onx hits officeagent-dev); re-claimed c03_67_idle 21:19.

## 24. Tick 22:59Z
- dev: D6r2 fe2fe7 RAN (c03_67_idle, report OA 7481266c16a fix.archive/54.z1-d6r2.md): G5 FAIL.  cihc-24 onx 14/24 (vs c54g3 22), off 1/24;
  keep-4 0/4 (al-grader grade.py l.55 crashes on dict gold; in-repo regrade still 0/6 'no sheet' = RCA A); formula cells 0/0.
  stream82 off 5/6, onx 4/6 (con65 0/265 after prg ok=0, fin170 330/348), 0 limit hits, CD#170 onx<off.  3 onx ERR = 60 s settle (RCA B).
  Goals: 82 G1, G3 met; 54 G1/G3/G5/G6, 82 G2/G4 not met.  Task held (clean:held) -- no rerun until fixes 1-4 of the report land.
