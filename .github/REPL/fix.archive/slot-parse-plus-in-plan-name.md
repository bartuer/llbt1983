# Dispatcher reported "no worker" for plan 70: a `+` in the plan filename breaks `slot sid`

## Symptom (2026-10-03, room core, cj00 dispatcher)
- At 03:40:31Z, `room-dispatch` posted `issue no worker` for each of 70/A, 70/B and 70/C.
- Workers had to be woken by hand with tmux send-keys (c12 took A, c10 took B, c03 took C).
- c09 still has 3 orphan slot sessions, idle since 03:40 and holding 3 of its 5 slots:
  - `c09_70_bf437a`
  - `c09_70_08e6d2`
  - `c09_70_37116c`

## Measured chain
1. **No candidate.** The only `core` member was the author (cj10_68_B). `candidates()` skips the task author, so `place()` fell through to `spawn()`.
2. **Spawn succeeded.** The gates admitted on cj00..cj08, and `plan-route.sh slot start` started `c09_70_<wi>` ("slot 3/5").
3. **`slot sid` crashed.** `plan-route.sh slot sid c09_70_bf437a` exits 1 with `line 279: $1: unbound variable`.
4. **Why it crashed.** The slot's ORCH_SLOT is `c09+cluster+70,prg+bin2md+<tid>`. `slot_parse` splits on `+` and gets **5** fields, because the plan is named `prg+bin2md`. It requires exactly 4, so it returns 1. Under `set -u`, `set -- $(...)` leaves `$1` unset.
5. **Result.** `sid` came back empty, so spawn logged `ROUTE_FAIL` even though the slot was alive. The dispatcher put c09 on `route_fail` and retried another box, which hit the same parse. With no box left, it posted "no worker". The live slots were never told the task, so they sit idle.

## Fix (not applied here, because it is orchestrator code)
- In `slot_start`, encode `+` in the plan field, the same way `.` is already encoded as `,`. Alternatively, have `slot_parse` treat field 1 as host, field 2 as repo, the last field as WI, and join everything in between as the plan.
- `spawn()` should `slot stop` a slot whose sid lookup failed, instead of leaving it orphaned.
- Regression test: run `slot start` / `slot sid` on a plan named `a+b.org.txt`.
- Workaround meanwhile: keep `+` out of `.org.txt` names.

## Sessions
- **Affected:** the 3 orphan slots listed above on c09. They can be stopped with `bin/plan-route.sh slot stop <name>`.
- **Woken by hand:** c12_267_prg-study, c10_267_bin2md-study and c03_267_R.
- **Owner:** the orchestrator room (59/60 tooling).
