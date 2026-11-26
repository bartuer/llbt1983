# Maintenance plans audit — 52 / 52r / 54 / 57 / 58 / 59 (frontier + kiss)

MEASURED 2026-10-01T04:40–05:15Z from c09 (c09_build). Sources:
`cli -r`, `room rooms`, `room -c {repair,reboot,orchestrator} tasks`, `recipes.sh svc --tsv`,
`journalctl -u {svc-reconcile,room-dispatch}` on cj00wsl, and a fleet grep of `events.jsonl`.
This audit extends `agentic-maintain-postmortem.md` (G1–G8) and does not restate it.

## 1. Architecture: two loops, one room bus

```
SERVICE LOOP (6 services x 31 boxes)
  detect   57 svc-probe.sh -> recipes.sh svc --tsv            (per box, per cell)
  sweep    59 svc-reconcile.timer @cj00wsl, every 10 min      (dedup key = box:svc:state)
  task     room repair  "svc BOX:SVC:STATE"  needs.box=BOX     ref = 58 runbook .org.txt
  dispatch room-dispatch @cj00wsl -> joined idle member on BOX, else spawn on BOX
  repair   worker session runs the 58 runbook (diagnose -> fix -> probe)
  close    reconcile grades a done task by re-probing it (pass -> closed, else failed)
  silence  59/B `room maint box=B until=..` mutes the sweep during planned work

SESSION LOOP (sessions x boxes)
  boot     50 fleet-vm-boot (VM comes back) -> 54 cli-restore (tmux + sessions) -> heal
  rescue   52r ERR classify (FORMAT / TRANSIENT / HOST) -> ladder (nudge, /compact, respawn)
  recover  52 `room recover ROOM` reopens tasks whose claimant is dead
  dead     54/H dispatcher skips joined members whose session is dead
```

Kiss verdict on the architecture: there is one detector per loop, one bus (the room) and one closer
(the probe). Nothing here needs a new daemon. **Every gap below is a missing edge, not a missing box.**

## 2. Done and deployed (measured, per plan)

| plan | doc state | code deployed | measured live |
|---|---|---|---|
| 52.recover | A–D DONE, **Goal G.1–G.4 `[ ]` (stale)** | `room ls --todo`, `cli --all --repo`, `room recover` | both commands run; recover is manual only |
| 52.session.rescue | A–E DONE | session-rescue.py classes FORMAT/TRANSIENT/HOST | claimant ERR -> dispatcher -> rescue; non-claimant ERR -> `issue --to human` only |
| 54.boot.heal | A–G DONE; H 1/4 | cli-restore, heal, WATCH_PY (03e599a) | H.2–H.4 being worked by c00_rescue (`cli -r`: 54.boot.heal/H) |
| 57.service.discover | DONE 5/5 | svc-probe.sh, recipes.sh svc | fresh sweep 05:10Z: 31 boxes, 1 DOWN (c08 wserver), 8 aserver OFF (expected) |
| 58.service.repair | DONE 4/4 | runbook + recipes | used as the reconcile task ref since b0476d8 |
| 59.agentic.orchestrator | **doc [0/5], all phases [0/N] (stale)** | A.1–A.3 6b70aec, B bfcc811, C (drift), D.1 7366e60, E.1 1441353, F.1 fix b0476d8/de517aa | orchestrator room: A–E done, F claimed by c11; 25 `cserver old` cells -> all closed by probe |
| 50.reboot.survive | Goal 4/4; C.5 `[ ]` | C.5 implemented by 51 D.3 | not re-tested after a real reboot |

## 3. Stale doc state (fix now, no new code)

- 52.recover Goal G.1–G.4: G.1/G.2 measured working. G.3/G.4 need the E.1 kill test; flip those only after it passes.
- 59: every item whose commit is listed in §2 and whose room task is `done`. Leave E.2 and F.* to their claimants (c10, c11).
- 50 C.5: covered by 51 D.3. The flip waits for the next real reboot (the reboot room's job).

R-ROOM (new, `copilot-instructions.md`) exists because of this section: work finished outside the room
leaves the plans out of date.

## 4. Gaps — one kiss cut each

| id | gap | evidence | kiss cut | plan / room |
|---|---|---|---|---|
| a | reconcile task ref was recipes.sh, so spawn refused it ("no worker" x28) | room-dispatch.py spawn() only takes `.org.txt` | **CLOSED** by b0476d8 + de517aa (ref = 58 runbook, stale tasks withdrawn) | 59/F (c10) |
| b | no automatic pull: 25 boxes ran a stale cserver | svc 04:50Z `cserver old:0f33de8` x25 | reconcile posts `old` cells; the worker runs box-pull. **Closed by the loop at 05:10Z.** Keep the timer-free design | 59/A+C |
| c | `room recover` never runs after a boot | no unit calls it | run `room recover` for each joined room at the end of cli-restore (the boot-heal path) | 54 Phase I |
| d | Windows Update / MDE WSL plug-in restarts WSL with no warning | `mde-wsl-plugin-update-restarts-wsl.md`; scattered boot times c01–c07 | detect, don't predict: a boot whose uptime is below the last-sweep age posts `finding wsl-restart box=B` to reboot, and cli-restore then posts done | 54 Phase I |
| e | no RAI / content-filter class in rescue | fleet grep: **0** real samples (positive control: our own grep line hit) | add a CONTENT class (regex on `content_filter\|ResponsibleAI\|filtered`); action = /compact then a reworded nudge, never a raw resend; test against a synthetic fixture | 52r Phase F |
| f | a non-claimant ERR only raises `issue --to human` | cli-sessions.sh err_report ~L237 | for a TRANSIENT/HOST class, run `cli --rescue NAME` once before posting the issue; escalate to human only on the second episode | 52r Phase F |
| g | no healthy pool: nothing keeps an idle session per room | `cli --enlist` is manual; pinned tasks wait | the reconcile tick counts idle joined members per dispatched room; below 1 it posts a `pool` task that the dispatcher spawns (spawn already exists) | 59 Phase G |
| h | hub SPOF: cj00wsl dispatches repair, reboot and orchestrator | `room rooms` dispatched=[cj00wsl] | a second hub runs the dispatcher in watch-only mode and takes over when the hub's heartbeat is older than 2 ticks (59 E.2 measures first) | 59 E.2 |
| i | live incident: c08 wserver DOWN, timer stopped 04:51:27 | svc 05:10Z | open repair task 20261001T050225Z-d404f6 (possibly the 59 F.1 planted DOWN; c11 owns it) | repair room |

Frontier decisions made here (all reversible):
- `:decision:` (b) stays timer-free. The loop closed 25/25 cells within one tick, so a fleet pull timer adds
  churn and no coverage.
- `:decision:` (d) is handled by detecting a restart, not by a maintenance calendar. Windows Update timing is not observable from WSL.
- `:decision:` (e) ships the class and fixture before any sample exists, because the cost of a missed filter
  is a session stuck forever. It is reversible: deleting one regex undoes it.

## 5. Distribution

Room tasks were posted per R-ROOM: service gaps (g, h) go to `repair` and boot/session gaps (c, d, e, f) go to
`reboot`, each with a ROOT task and an integrate barrier. The task ids are listed in §6 when posted.

## 6. Results

| room | task | plan/WI | state | sha |
|---|---|---|---|---|
| reboot | 20261001T050537Z-f7dc9a | ROOT | done (children done) | |
| reboot | 20261001T050539Z-c62e58 | 52r G (gaps e, f) | done | 2254dba |
| reboot | 20261001T050540Z-3b13bb | 54 I (gaps c, d) | done | aa845ac |
| reboot | 20261001T050540Z-6e5b49 | integrate (deps both) | done | (this commit) |
| repair | 20261001T050541Z-86a1c6 | ROOT | done (children done) | |
| repair | 20261001T050541Z-da2269 | 59 G (gap g) | done | ac05e44 |
| repair | 20261001T050542Z-baf246 | integrate (deps 59 G) | done | (this commit) |

The integrate workers filled in the state and sha columns.

**repair / 59 G result (gap g, cj00).** `bin/svc-reconcile.py` now has a G.1 pool block.
When a `--chans` channel has a claimable non-pool task and no free idle joined member,
the reconciler posts exactly one `pool CHAN` task (ref plan 59, wi 59/G).
A free idle member is a room member that `room._live_names()` reports idle and that holds no claim.
Dedup works on a live task with the same title.
G.2 stub test (`ROOM_DIR` plus a `ROOM_LIVE_REG` stub):
- 0 idle members and 1 open task: 1 POOL posted.
- 1 idle member: 0 posted.
- second tick: HAVE, 0 posted.

The live dry-run was otherwise unchanged.
A live tick posted `svc cj00:cserver:DOWN` (f96e7b). At claim time cserver was ok, so the DOWN was transient.
The residual problem was `tools old:1`: cli-restore.py had drifted on cj00.
It was reinstalled with the recipes.sh REPAIR line, and `svc -b cj00` now reports 6/6 ok + tools.


**reboot / 52r G result (gaps e, f; c10, 2254dba).** session-rescue.py now has a CONTENT class
(`content_filter|ResponsibleAI|...`), checked before FORMAT. It runs /compact and then a reworded nudge;
it never resends the raw prompt. cli err_report auto-rescues a TRANSIENT/HOST ERR once per episode
(mkdir claim, sid flock) and posts the human issue only if the next refresh is still ERR
(`CLI_ERR_RESCUE=0` turns this off). Re-verified on c09: `52.rescue.test.sh` 32 PASS 0 FAIL.

**reboot / 54 I result (gaps c, d; c10, aa845ac).** cli-restore.py `new_boot()` compares btime with
`~/.copilot/cli-restore.stamp` and posts ONE `wsl-restart` finding to reboot. After heal, `after_boot()`
runs `room recover CHAN` for each room of a restored row. Re-verified on c09: `54.boot.heal.sh boot`
7 PASS 0 FAIL (the worker's full run was 43/43). Open item: the first real WSL restart has not happened yet,
so no live `wsl-restart` finding exists.

**Also closed during the window:** 54 H.2–H.4 (c00_rescue: 844c214, 75a5644). 59 G was flipped in the plan doc by
this integrate.

## 7. Still open after this round

- Gap h (hub SPOF): 59 E.2 measure, then a watch-only second dispatcher.
- 59 F.1/F.2 E2E (c11), and the 59 Goal/phase checkboxes A–E (orchestrator u2).
- 50 C.5 (the next real reboot).  52.recover G.3/G.4 closed 2026-10-01 (52.recover.sh ALL PASS x2 on c09, plus the C.2 run 3 kill test).
- Live: helix alserver DOWN, open repair task 1a518b (owner = plan 56).
- RAI class: no real sample yet. When one appears, add it to the fixture.
