# ISSUE: 3 container sessions (c02c, c14c, cj05c) "crashed" on 2026-10-02

Status: OPEN. The fix is plan 68 Phase R (0/4), plus the R0/R5 work items proposed below.
Earlier note: `ctr-session-lost-on-container-recreate.md` (the c02c hand-respawn recipe).

## Symptom

| ctr session | sid | last event | killed at | state 15:03Z |
|---|---|---|---|---|
| c14c `c14_container_core` (267 tree author) | 4bc9b027 | 12:20:49 turn_end (idle) | 12:31:33 | gone, never respawned |
| cj05c `cj05_68_t73` (plan 68 author, wrote Phase R) | 18ea4443 | 12:28:37 turn_end | 12:31:30 | gone, never respawned |
| c02c `c02c_68_probe` (plan 68 bin2md probe) | bfee4e9a | mid-tool | ~12:2x **and** 12:47:49 | respawned by hand at 12:25 and 13:25; idle, WAIT |

- No CLI crashed. None of the dead sessions' events.jsonl files has a
  `session.shutdown` line, and there was no OOM (`dmesg` shows 0 OOM-kill
  lines on c14 and cj05).
- The containers report `restarts=0` and `StartedAt == Created`. That
  pattern means the containers were deleted and created again, not restarted.

## Root cause (measured)

**1. Two uncoordinated image rolls deleted the containers, and with them every tmux session inside.**
`bin/oa-image-roll.sh` line 56 runs `docker rm -f officeagent-dev`, then
`container-up.sh`. The container's tmux server lives in the container's PID
namespace, so every copilot pane inside dies with it. Two actors ran this
script on overlapping boxes, 20 minutes apart:

| actor | trigger | boxes | maint posted? |
|---|---|---|---|
| `c06_67_idle` | 267 A.6/A.7 roll to merge-71430a5, then e1946d1 | c00-c07, cj07 | yes, repair 12:10:53-12:11:00 (9 boxes) |
| `36-agent-room-u2` | svc-reconcile task **8fdd8b** "aserver old:43f1923 on 22 boxes" | c08-c17, cj00-cj11, helix | **no** |

- c14 and cj05 were rolled by **8fdd8b** (A6ROLL start 12:24:4x, `docker rm`
  about 12:31, `/tmp/a6-roll.log`). No maint window was posted for either box.
- c02 was recreated **twice**:
  1. the 71430a5 roll at about 12:2x, which killed c02c_68_probe. cj05_68_t73
     respawned it by hand at 12:25:46 (`session.resume`).
  2. the 12:37Z `m49build` of merge-e1946d1, followed by a recreate at
     12:47:49 (`/tmp/cup267.log`), which killed it again. c00_cli_fix
     respawned it at 13:25:40.

  The 8fdd8b fix (bin2md pin fetch, then e1946d1) landed while 267 A.6 was
  still rolling, so every box got a second image within one hour.

**2. Nothing records or restores container sessions.**
- A WSL session survives a reboot through `cli-restore.py` (systemd) and
  `~/.copilot/tmux-manifest`.
- The container has neither: no systemd, no restorer, no manifest
  (plan 68 Phase R, :MEASURED 12:25Z).
- The session **state** survives, because `/root/.copilot` is bind-mounted
  from `/root/.officeagent/copilot`. Only the **process** is lost, so a
  respawn is just one `tmux new-session` per (name, sid) pair. No script
  does it.

**3. Nothing detects the loss.**
- The container `/health` returns healthy right after the recreate, so
  svc-probe shows green. 8fdd8b was graded `ok 22 boxes` at 12:50.
- The room join of a dead ctr session stays valid. `c02c_68_probe` is still
  `join` in core, so the dispatcher keeps trying to wake a pane that is gone.
- `cli -r` drops the row without any signal (no EXIT/DEAD state for a
  `<box>c` session).

**4. The repair task can never be claimed.**
- al_build posted repair **304395** at 12:56: "respawn container CLI sessions
  on c14c,c05c". Its `needs` was `{"tier":"wsl"}`, with no box pinned.
- Between 13:00 and 13:23 every candidate answered `pass rl429 N>=3 (shared
  Scenario RPM spent)`.
- At 13:15 room-dispatch posted `no worker` (issue 587788).
- The task is still **open** at 15:03Z.

  The rl429 gate (f89975b) blocks *all* LLM work during a 429 storm. A
  respawn needs **zero** LLM calls (`docker exec tmux new-session`), yet it
  is gated as if it were an LLM task.

**5. The respawn trap made the first repair look like an auth failure.**
- A plain `docker exec .. tmux new-session "copilot .."` skips `/root/.bashrc`.
  That file is where `COPILOT_PROVIDER_TYPE/BASE_URL/API_KEY` are set
  (BYOK provider: the host lserver at `host.docker.internal:11434`).
- Without them the CLI shows "Please use /login". Container copilot never
  uses a GitHub login: the `managed_settings ... no authenticated GitHub
  host` log line is normal.
- The respawn must run under `bash -ic`, which `cli` rescue does not do for
  `<box>c` today.
- c02c's 13:25 respawn had the env, but its nudge prompt was typed during
  CLI load and sat unsubmitted. The pane showed STALL for 33 min until a
  bare Enter at 13:27.

## Why it repeats

| fleet event | WSL session | ctr session |
|---|---|---|
| WSL reboot | restored (cli-restore) | lost |
| `docker rm -f` (oa-image-roll, oa-roll fallback, container-up when not Running) | n/a | lost |
| copilot self-update (fixed by `COPILOT_AUTO_UPDATE=false`) | ok | -i dropped |

Every OA image change (bin2md.rev, Dockerfile) now goes through
`oa-image-roll.sh` on 22–31 boxes. Each roll kills every ctr session on
the fleet.

## Fix (proposed WIs, for plan 68 Phase R)

- **R0 (new; cheapest, removes ~all cases):** `oa-image-roll.sh` (and any
  other `docker rm -f` site):
  - Before `rm`, snapshot the sessions:
    `docker exec officeagent-dev tmux ls -F '#S'`, minus `api-server`, plus
    each pane's sid from the copilot pid args (`--resume=`/`--session-id`).
    Write them to `/root/.officeagent/copilot/tmux-manifest` (bind-mounted).
  - After `container-up.sh` and `/health`, respawn each one:
    `docker exec -w /workspace/<repo> officeagent-dev tmux new-session -d -s
    NAME "bash -ic 'copilot --model M --resume=SID --allow-all-tools'"`.
  - Print `CTRSESS=restored:N/N`.
  - :test_tool: on the box `/tmp/a6-roll.log` shows `CTRSESS=restored:N/N`,
    and `cli -r | awk '$2=="<box>c"'` lists the same names after the roll as
    before it.
- **R1 (as planned):** `cli-restore.py supervise` inside the container,
  reading the same manifest. It covers recreates that do not go through the
  roll script (container-up's not-Running path, a dockerd restart).
- **R5 (new):**
  - svc-reconcile / `recipes.sh maint` must post `maint` for **every** box
    a roll touches. 8fdd8b posted none.
  - A second roll must not start on a box while a maint window from a
    different author is open (c02: two rolls, two kills).
- **R6 (new):** zero-LLM repair tasks (respawn, restart) carry
  `needs.llm=false`, and the rl429 gate skips them. Otherwise a 429 storm,
  which is exactly when sessions die, blocks the repair (304395).
- **R7 (new):** `cli -r` shows `DEAD` for a `<box>c` session whose last room
  line is `join` but whose tmux is gone. Today the row just disappears.

## Immediate repair

c14_container_core and cj05_68_t73 are still dead. Respawn each one with
the `bash -ic` recipe in `ctr-session-lost-on-container-recreate.md`, using
sid 4bc9b027 on c14 and sid 18ea4443 on cj05. Then close 304395. Its title
says c05c, but c05c had no live ctr session at the 12:47 roll (only
`api-server`), so there is nothing to respawn there.

## Evidence commands

```
ssh <b>wsl 'docker inspect officeagent-dev -f "{{.State.StartedAt}} {{.RestartCount}} {{.Config.Image}}"'
ssh <b>wsl 'grep -E "A6ROLL|CTRUP" /tmp/a6-roll.log; cat /tmp/cup267.log'
ssh <b>wsl 'sudo tail -1 /root/.officeagent/copilot/session-state/<sid>/events.jsonl'   # no session.shutdown = killed
ssh cj00wsl 'cat /var/lib/agent-room/repair.jsonl' | jq 'select(.reply_to|tostring|test("8fdd8b|304395"))'
```


## Fix landed (2026-10-02, aa70073 + 37e3873)

| WI | change | measured |
|----|--------|----------|
| R1 | `cli-restore.py` container-aware: boot = btime + PID 1 starttime (btime alone is the host's -> a recreate looked like "same boot"); SKIP adds `api-server`; finding `ctr-recreate box=<b>c` goes to **repair**; `FLEET_BOX` names the box | c14 boot_time 12:31:33Z == docker StartedAt |
| R1 | the restorer runs IN the container: container-up.sh step 5g, plus the host's 60 s `save-all` tick calls `ctr_ensure()` (container-up.service is installed on 0/30 boxes) | sweep: 30/30 `ctrsup=y` (helix unreachable) |
| R0 | `oa-image-roll.sh` saves the ctr manifest (bind mount `/root/.copilot`) before `docker rm -f`, grades the new ctr's restore `RESULT` as `CTRSESS` | next roll |
| R5 | `oa-image-roll.sh` posts `maint box=B until=+45m` to repair; `A6ROLL=HOLD` if another author holds B's window (FORCE=1) | next roll |
| R6 | `needs.llm:false` skips the rl429 gate (room_gate `_refuse(llm=)`, room `gate`, room-dispatch spawn) | unit + room-dispatch.test OK |
| R7 | `cli -r` DEAD for a joined `<box>c` with no tmux | deferred |

Repair: `cli-restore.py restore --lost --window 3600` inside the ctr brought back
c14_container_core (4bc9b027) and cj05_68_t73 (18ea4443): both at the prompt and still
joined to core.  Each posted `ctr-recreate ... restored=1` to repair.  The manual path is now
one command per box:
`docker exec -e FLEET_BOX=<b> officeagent-dev python3 /workspace/cluster/bin/cli-restore.py restore --lost --window 3600`.
