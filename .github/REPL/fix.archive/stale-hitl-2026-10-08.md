# Stale HITL / failed-twice sweep -- 2026-10-08T06:1xZ (cj10_orch_orch)

Source: raw hub logs (cj00wsl `/var/lib/agent-room/{repair,dev,topic,cih,core.container}.jsonl`),
every `kind=hitl` since 2026-09-28 (22), joined to replies and to `room -c <chan> tasks` (same wi = successor).
Each line was re-checked against the live state (git refs, svc grid, ssh), not just the room text.

## A. Still UNSOLVED -- need a human or a decision

| hitl | since | item | evidence now (06:1xZ) | ask |
|---|---|---|---|---|
| repair 1ff45f | 10-07 04:24 | c01 tserver DOWN (WAM TOKEN_FAILED) | `svc c01`: `tserver DOWN 65a74e9` | **FIXED 07:05Z** -- not a logon problem: ssh/systemd interop `/run/WSL/2_interop` lands in Windows session 0, WAM refuses there; the user's RDP session 2 sockets mint silently. cluster 36a4afe ado-token.mjs retries other `_interop` sockets; deployed to c01 /opt/fleet-token; `/token/ado` 200 Bearer; svc no longer DOWN |
| dev b684c4 | 10-08 02:43 | plan 84 D-shared + D9 interrupts | plan 84 still has 2 live `:interrupt:`; B.0 already LANDED bin2md 6879ad1 (84/B done) without the ruling | rule D-shared (ratify or revert 6879ad1) and D9 (soffice recalc) |
| dev 16b2fe | 10-08 05:36 | 54/Z gate G5 | 54/Z failed: cihc-24 onx 20/24, 21/24 < 22; formula cells onx 6/43 < off 9/43 | iterate (OA 3f5b8d4 "digit codes as TEXT" is the latest try) or re-set G5 |
| topic f716f8 -> 22628d | 10-08 03:06 | 81/E gold gate | successor 22628d OPEN: gold.p81.r2 224/250 = 89.6 < 90.2 (base 228) | accept -0.6pp / keep climbing; 81/Z afde88 blocked on it |
| topic 417803 | 10-08 03:37 | 84/E cost | failed: answer size p90 +6.39% > +5% (p95 latency and L2 delta OK) | accept +6.4% or tighten |
| topic 56c089 | 10-08 03:01 | 84/A f84-carry gate | blocker was shared-formula children; B.0 now landed (6879ad1) -> re-run is unblocked; 84/C still `review` | re-open 84/A after 84/C closes; 84/Z 76d4d9 waits on A,C,E |
| cih e3ed75 | 10-07 09:14 | 272/Z (ssg_agent) gate | 718cc2 failed, no successor: onx 16,13,12/24 | re-plan or close 272/Z |
| core.container 02788a | 10-02 10:38 | 68/D deps | deps now exist (archive/core.PIN, bin/core-install.sh; 68/A,B done) but 68/C FAILED and 68/D task is still the old failed 79bcf5; 68/Z open | decide 68/C (3 red boxes: c13, cj04, helix) then re-post 68/D |

## Rulings 2026-10-08T06:18Z (applied 06:21Z)
:USER_VERBATIM_2026-10-08T06:18Z: "81/E accept, DONE 84/E accept, DONE, 84/A rerun, 272/Z ABORT, 68 C/D ABORT, 54/Z retry 84D hold other fix ready"
- 81/E 22628d -> done; 84/E 81c4b0 -> done ref=9d1dfcd; 84/A 2d3e53 -> open (rerun);
  54/Z 55c5a5 -> open (retry); 272/Z 718cc2 -> closed (ABORT); 68/D 79bcf5 + 68/Z b05cb6 -> closed (ABORT);
  84/D stays done, phase HALT (hold).  Still open: 84 D-shared / D9 (c01 token fixed 07:05Z, 36a4afe).

## B. Stale but effectively FIXED / superseded (safe to ignore)

| hitl | item | why closed |
|---|---|---|
| repair c6b775 | Excel build mix | acked: user ruling, plan 61 beecd20 |
| repair 70e2e4 | OA merge main-v26c92c0-sync (49/M) | `merge/main-v26c92c0-sync` is an ancestor of `dki_research/excel_agent_ghcp_container` (0 commits ahead) -> merged |
| repair abbdd5 | helix WV2 pin 149 (elevated shell) | plan 61 CLOSED @2b0f47d; helix now has WebView2 154.0.4258.53/.62 and the pin script is gone -> pin request moot. NOT verified that 154 is the wanted build |
| repair 4959c2 | 59/A c10508 (c03 unpushed OA WIP) | later 59/A rolls done (6e66b2 @071c5bf, ce3390 @54730e2) |
| repair 164637 | 75/D fafe60 claimed by cj04_oa_smoke (idle) | session gone from `cli -r`; plan 75 Phase D is DONE [9/9]. Task row still says `claimed` -- cosmetic, close it |
| cih f03185 / d8ca6e / 8ddfc8 | 53/C, 53/R, M.2b claimant GONE | all three now `done` |
| topic f7ba95 | 81/D re-run | human ruled; a5953a withdrawn, re-chained |
| topic 89675b, 1ff4a3, 53f443, c1eeae, 0323e7 | 75 W.ls.spread, W.iter4, K3, K1, K6.1 | the failure was the result (round committed / lever EXHAUSTED / net negative); K6 successors done @71a1d85. No action |

## Notes
- `room read --all` only shows lines past this session's cursor; a full sweep needs the hub files
  (see the snippet in this commit's message, or `python3 -c 'import room; room.hub_run("cat ...")'` from bin/).
- The dispatcher's "failed twice" HITL never gets a reply when a successor task is posted, so every
  such line stays open forever.  A successor with the same wi (done/open) should auto-ack it.
