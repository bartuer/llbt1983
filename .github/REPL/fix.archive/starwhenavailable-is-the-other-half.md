# A PT1M trigger is only honoured while the box is AWAKE — `StartWhenAvailable` is the other half

Measured on helix 2026-09-11/12, after the user asked "check what happen on
Windows ssh nx relay, there is no 2323 on sv", then "why C01 and C02 Windows
nx relay pretty stable but helix similar ssh relay 2323 always broke?".

This document is a **correction and completion of**
[`fleet-tunnel-restartcount-is-decorative.md`](fleet-tunnel-restartcount-is-decorative.md)
(item 9.25). That fix — add a 1-minute repeat trigger — is real and it
worked. It is **not sufficient**, and this is the half that was missing.

## The answer to "why helix and not C01/C02"

It is not the task definition. I diffed both XMLs field by field and they
are **identical** except the forward list:

| | forwards |
|---|---|
| C01/C02 | `-R 2301:localhost:22` (one) |
| helix | `-R 2323:127.0.0.1:22 -R 11434:127.0.0.1:11434` (two) |

Same principal (`S-1-5-18`/HighestAvailable), same `BootTrigger` + `PT1M`
repetition, same `RestartOnFailure 999/PT1M`, same `IgnoreNew`, same
OpenSSH 9.5p2, same `relay2.key` (identical fingerprint
`SHA256:TQmRjHU/rm3w8bdBEpVjuohJFPeErc8vSXvrRcsupUY`), no `ssh_config` on
either box, `C:\Users\nx\.ssh\config` absent on both.

**The difference is that helix SLEEPS and C01/C02 CANNOT.** Measured:

```
helixwin  Kernel-Power id=42 (sleep) x11 in 7 days
          powercfg /a  ->  "Hibernate, Fast Startup" AVAILABLE
          DC STANDBYIDLE = 0x258 (600 s)
C01win    Kernel-Power id=42  x0
          powercfg /a  ->  all standby states unavailable
                           ("the hypervisor does not support this")
          DC STANDBYIDLE = 0
ssh.exe uptime   helixwin 29 min   |   C01win 2416 min (40 h)
```

Both are `Model: Virtual Machine`, both `ChassisTypes 3`, neither has a
battery — but only helix's host actually suspends it. **C01/C02 are not
more correct, they are merely never tested.** They carry the identical
defect and it cannot fire.

## Root cause — a missed tick is DISCARDED, not deferred

`StartWhenAvailable` was **False** on all three boxes. With it False, a
trigger time that falls while the machine is asleep is dropped; Task
Scheduler waits for the next *aligned* tick instead of running the missed
one. The scheduler says so itself, in the log, naming the setting:

```
09-11 14:35:16  Kernel-Power id=42     enter sleep
09-11 14:37:01  fleet-tunnel id=322    last refused launch (healthy tick)
                ... 7 h 23 m asleep, NO ticks at all ...
09-11 22:00:31  Kernel-General id=1    time jumped 14:37:08 -> 22:00:31
09-11 22:01:54  fleet-tunnel id=201    "successfully completed"  <- ssh.exe exits
09-11 22:01:54  fleet-tunnel id=102    instance finished
09-11 22:06:34  fleet-tunnel id=153    "did not launch ... as it MISSED ITS
                                        SCHEDULE.  Consider using the
                                        configuration option to start the
                                        task as soon as possible after a
                                        missed start."
09-11 22:07:01  fleet-tunnel id=107/129/100/200   launched, PID 22560
09-11 22:08:01  fleet-tunnel id=322    back to the healthy steady state
```

:hard-rule: **`id=153` names the fix in its own message text.** It is the
only event in this incident that is directly actionable, and it is easy to
scroll past because it sits between two hundred `322`s.

The resulting gap is **~5 minutes** between the tunnel dying at 22:01:54
and respawning at 22:07:01, on a task whose repeat interval is **one
minute**. The 9.25 fix promised a 5-second worst case and delivered 5
minutes, because 9.25 was proven by *killing the process on a running box*
— a scenario where `StartWhenAvailable` is irrelevant. **The destructive
proof did not cover the failure mode that actually occurs.**

## The 22-hour blind spot — `IgnoreNew` over a zombie

Separately and more seriously, the scheduler spent almost a full day
refusing to act:

```
fleet-tunnel id=322 ("launch ignored, instance already running"):
  1005 events, 09-10 16:21 -> 09-11 22:43
  09-11 00h..13h:  60 per hour, EVERY hour   = 60/60 min, ALL suppressed
only 15 real starts in 3 days
```

`MultipleInstances=IgnoreNew` means the 1-minute retry is discarded while
*any* instance lives — including one that is locally alive and remotely
dead. The tick is not a health check; it is a launch attempt, and launch
attempts are exactly what `IgnoreNew` suppresses.

:trap: **`0x800710E0` / `id=322` is documented by 9.25 as the healthy
steady state, and that is true — which is what makes it useless as a
signal.** The same event means "healthy, nothing to do" and "a zombie has
held the slot for 22 hours". Only the *duration* distinguishes them.

**Do NOT fix this with `MultipleInstances=StopExisting`.** It reads like
the obvious hardening and it is an outage generator: the tick would kill
the live tunnel every 60 seconds. `IgnoreNew` is what makes the repeat
trigger a no-op on a healthy box (9.25 measured this from the other
direction — PIDs unchanged over 7 ticks). The zombie problem belongs to
the relay, below.

## The relay holds the stale listener for ~2 hours

Reproduced directly. `SIGSTOP` on a forwarder is exactly what sleep does
to the TCP flow — silent, no FIN:

```
22:46:32  SIGSTOP'd the forwarder  == machine asleep
22:47:04  t+30s   REBIND STILL BLOCKED
22:48:39  t+120s  REBIND STILL BLOCKED
22:51:50  t+300s  REBIND STILL BLOCKED   (still blocked when the test ended)
```

and the client-visible error is the one this repo already knows:

```
debug1: remote forward failure for: listen 2323, connect 127.0.0.1:22
Error: remote port forwarding failed for listen port 2323
```

sv has **no `ClientAliveInterval`** (`ClientAliveInterval 0`,
`net.ipv4.tcp_keepalive_time = 7200`), so an orphaned sshd keeps its
reverse listeners for roughly two hours. Client-side
`ServerAliveInterval=15` **cannot help** — the orphan is on the *server*
side. This is precisely the "stale owner is still possible" section of
[`reverse-ssh-tunnel-lifecycle.md`](reverse-ssh-tunnel-lifecycle.md),
now observed rather than hypothesised.

## `ExitOnForwardFailure` couples the two forwards

helix carries two `-R` flags, C01/C02 carry one. Measured — a *free* port
bound alongside a taken one:

```
-R 2398(free) -R 2323(taken)
  ->  Error: remote port forwarding failed for listen port 2323
  ->  probe 2398: Session open refused     # the HEALTHY forward died too
```

So contention on **11434** alone takes down **2323**. The flag is still
correct (9.25's reasoning holds: a duplicate must not survive forwarding
nothing), but it means helix has two ways to lose SSH and C01/C02 have one.

## The fix — APPLIED 2026-09-12, with a negative control

One setting, applied to all three live boxes:

```powershell
$t = Get-ScheduledTask -TaskName fleet-tunnel
$s = $t.Settings
$s.StartWhenAvailable = $true
Set-ScheduledTask -TaskName fleet-tunnel -Settings $s
```

`Set-ScheduledTask -Settings` does **not** disturb the trigger array —
verified field-by-field after, because `-Trigger` famously does (9.25):

```
MSFT_TaskBootTrigger  enabled=True  rep=
MSFT_TaskTimeTrigger  enabled=True  rep=PT1M
```

**It does not churn a live tunnel**, which is the property that makes it
safe to roll fleet-wide: C01's `ssh.exe` PID **4452, 40 hours old, was
unchanged** by the repair.

### Proven by breaking it on purpose

A repair verb that has only ever printed PASS is not a verified repair
(R-MEASURE — the probe needs a positive control too). So C02 was broken
deliberately and the audit had to notice:

```
$ fleet.py tunnel                      # C02 deliberately reverted
helixwin   True   IgnoreNew   1  ,PT1M  OK
C01win     True   IgnoreNew   1  ,PT1M  OK
C02win     False  IgnoreNew   1  ,PT1M  StartWhenAvailable=False (missed ticks DISCARDED)
VERDICT: FAIL — 1/3 box(es) exposed: C02win        EXIT=1

$ fleet.py tunnel --boxes C02win --fix
C02win     True   IgnoreNew   1  ,PT1M  OK          EXIT=0

$ fleet.py tunnel
VERDICT: PASS — all 3 box(es) supervise correctly   EXIT=0
```

:trap: **the audit's FIRST version returned a false PASS.** `BOOT` came
back empty for every box and the check read empty as "not missing":

```
helixwin   True   IgnoreNew         ,PT1M  OK     <- BOOT column BLANK
```

Cause: in PowerShell a bare `.Count` on a filtered pipeline that matches
**one** object yields nothing. `@(...)` around it is load-bearing. **A
blank field is an unmeasured field, never a passing one** — the audit now
requires `BOOT` to be a digit >= 1.

## Where the fix lives

| artifact | change |
|---|---|
| `bin/fleet.py tunnel [--fix]` | NEW verb: per-box audit + idempotent repair |
| `bin/helix-tunnel-task.ps1` | `-StartWhenAvailable` added to the settings set |
| `bin/provision.ps1` | same flag added to **`wsl-fleet-anchor`** |

`wsl-fleet-anchor` was fixed *because* it has the same shape — SYSTEM/S4U,
boot + PT1M, long-lived action. 9.25's closing lesson was that a rule
learned for one task is not learned for the fleet until every task of that
shape is checked; that lesson applied to this document's own finding, and
this time it was carried across in the same session.

## Rules earned

1. **A repeating trigger without `StartWhenAvailable` is an
   AWAKE-ONLY supervisor.** Ticks that fall inside a sleep are discarded,
   not deferred. Any box that suspends needs both.
2. **Prove a supervisor against the failure that ACTUALLY happens.**
   9.25 killed a process on a running box and measured 5 s. The real
   event was a 7-hour sleep and it cost 5 minutes. A destructive proof
   that skips the true trigger validates the wrong path.
3. **`id=153` is the highest-value event in this log and the easiest to
   miss** — it is buried among hundreds of `322`s and it names its own fix.
4. **The same event can mean "healthy" and "wedged 22 h".** `322`/
   `0x800710E0` is both. When an event is the documented steady state, it
   can no longer serve as a health signal — measure duration, or measure
   the far end.
5. **A box that never fails is not a box that is correct.** C01/C02 looked
   stable because their hypervisor forbids sleep, not because their config
   differed. Check the siblings' *environment*, not just their settings.
6. **`@()` before `.Count`** — a one-element pipeline otherwise reports
   nothing, and a blank silently passes a "missing?" test.

## Residual, NOT fixed here

- **sv has no `ClientAliveInterval`.** This is the single highest-value
  remaining change (~45 s orphan reap instead of ~2 h, fleet-wide) and it
  needs a real shell on sv; the `relay2` key is restricted to
  `command port-forwarding`, so `ssh sv <cmd>` returns exit 1 by design —
  that is **not** a fault, and only `-W` probes work with this key.
- **helix still sleeps.** `powercfg /h off` + `standby-timeout-dc 0` would
  make it match C01/C02. Not applied: it changes a box the human uses
  interactively, so it is theirs to decide.
- **C01's TaskScheduler Operational log is DISABLED**
  (`IsEnabled=False`) — C01 may have had silent failures nobody saw. helix
  has 16528 records; C01 has none. Enable it for symmetric visibility, or
  the next comparison will again mistake "no evidence" for "no problem".
