# Orch never-fail: why plan 93 stopped overnight, and what now keeps it alive

Repair 2026-10-12. User: "c05 and c03 (back of c05 on plan 93) has lots of
session error, but we never successfully find and auto repair them ... make
sure the orch of a plan never fail and backup should also be carefully repair
and keep running".

## Three root causes (MEASURED)

| # | symptom in events.jsonl | cause | fix |
|---|---|---|---|
| 1 | `400 messages.N.tool.content.str: Input should be a valid string` (replays on every send = FORMAT) | lserver forwarded array/null tool content upstream | lserver 260e37b `repairToolCallOrdering` flattens to string; cluster f966aa7 bundle; rolled fleet |
| 2 | `502 TOKEN_WSL_WAM_BRIDGE_FAILED ... BOOTSTRAP_FAILED - powershell.exe: Invalid argument` (c03_93_orchbak, 14:08Z) | **stale WSL interop socket**: `/run/WSL/1_interop -> 2_interop` is dead on every box checked (c00..c10, cj00); lserver inherited it, so every Windows exec failed. Not a logon / WAM gate: `WSL_INTEROP=/run/WSL/2845_interop cmd.exe` works | lserver e91e010 `ensureLiveWslInterop()`: probe `cmd.exe /c exit 0`, else adopt newest live `/run/WSL/*_interop` before every bridge run; cluster 80eeced bundle; rolled fleet (27 OK, c14 c17 cj05 cj11 unreachable) |
| 3 | `429 rate_limit ... retried 5 times` | rpm-alloc share ~2 RPM/box on busy boxes; 5 retries exhaust it | watchdog backs off and re-tries; not a code fault |

## Why nothing auto-repaired

- svc-probe saw it (`cli=err`) and svc-reconcile posted `svc c03:cli:bad`
  every ~45 min overnight -- but the task requires a worker ON the broken box,
  whose model path was the broken thing: tasks closed `probe: ok before claim`
  or `no worker for ...`.
- session-rescue.py (ladder: continue -> kill+repair+resume -> rewind) only
  ran inside `cli -r` with `--only TRANSIENT,HOST`; FORMAT 400 never qualified.
- plan-route.sh `--watch` restarts EXITED panes only from its own registry,
  only while someone runs it; an exited orch CLI (c03_93_orchbak sat at
  `bash` for 11 h) had no owner.

## The fix: bin/orch-watchdog.{sh,service,timer} (e25d69a, box-bootstrap 4b00c92)

Per box, systemd, every 3 min, 0 model calls except one tiny gate probe:
- every tmux session with `ORCH_SID` (plan-route slots, orch/backup panes);
- `session.error` older than 120 s -> `session-rescue.py rescue NAME` (all
  classes; causes 1+2 are now fixed upstream so replay succeeds);
- name `*_orch*` and pane back at a shell -> `h MODEL --resume=SID --autopilot -i continue`;
- gate: local lserver completion must succeed first, else post one `issue` to
  room repair and wait (resuming into a dead model path just re-errors);
- per-sid backoff 300 s doubling to 3600 s; every action posts a `finding`
  to room repair (`from orch-watchdog-<box>`).

Verified c03 2026-10-12T01:39Z: throwaway `c03_wdtest_orch` exited ->
watchdog typed resume -> `session.resume` event, pane back on `copilot`.
Installed + active on 31 boxes (`systemctl is-active orch-watchdog.timer`).

## Rules for an orch + backup

- Name orch panes `<box>_<plan>_orch*` and set `ORCH_SID` (plan-route slot
  start does) -- that is what the watchdog keys on.
- Put the backup on a DIFFERENT box from the orch, so one box's model path
  (WAM/interop/429) cannot take both down.
