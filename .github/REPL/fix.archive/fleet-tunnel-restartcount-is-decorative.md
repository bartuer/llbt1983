# `RestartCount=999` never fired — the fleet-tunnel supervisor is boot-only

Measured on helix 2026-09-10, 15:58–16:15, after the user reported
"why helix windows nx ssh failed?" and then, mid-diagnosis, "now it
recover, why?".

Both halves have the same answer and it is not the one the task
definition advertises.

## Symptom

```
ssh -W 127.0.0.1:2323  sv  ->  channel 0: open failed: connect failed: Connection refused
ssh -W 127.0.0.1:11434 sv  ->  channel 0: open failed: connect failed: Connection refused
ssh -W 127.0.0.1:2301  sv  ->  SSH-2.0-OpenSSH_for_Windows_9.5     (C01 fine)
ssh -W 127.0.0.1:2302  sv  ->  SSH-2.0-OpenSSH_for_Windows_9.5     (C02 fine)
```

`helixwin` is `Hostname 127.0.0.1 / Port 2323 / ProxyJump sv`, so with
2323 unbound the alias cannot resolve to anything. **helix's Windows
sshd was healthy the whole time** — `Get-Service sshd` = `Running`,
`sshd_config` = `Port 22`, `Get-NetTCPConnection -LocalPort 22` = PID
5152 on both `::` and `0.0.0.0`. Nothing on the box was broken. Only
the path *into* it was, exactly as
[`restarting-sshd-kills-the-tunnel.md`](restarting-sshd-kills-the-tunnel.md)
predicts.

## Root cause — Task Scheduler's "restart on failure" does not cover this

The task is defined the way C01/C02 are, and the way plan-01 9.22
recorded as correct:

```
Principal   SYSTEM / Highest / LogonType=ServiceAccount
Trigger     MSFT_TaskBootTrigger          <- the ONLY trigger
Settings    MultipleInstances=IgnoreNew
            RestartCount=999  RestartInterval=PT1M
            ExecutionTimeLimit=PT0S
Action      ssh.exe -N ... -R 2323:127.0.0.1:22 -R 11434:127.0.0.1:11434 root@sv
```

The event log tells the whole story:

```
09:44:00  id=111  Task Scheduler TERMINATED instance a1770480   (0x8007050B)
09:45:49  id=118  launched instance eb7743ea DUE TO SYSTEM STARTUP   <- reboot
15:35:19  id=201  "successfully completed" ... return code 2147942655 = 0x800700FF = 255
15:35:19  id=102  "successfully finished" instance eb7743ea
          (nothing further until I intervened at 16:10)
```

And the decisive negative measurement:

```
Get-WinEvent ... | Where-Object { $_.Id -in 328,329,331,332 }
  ->  NONE - no restart-on-failure ever fired
```

**`RestartCount`/`RestartInterval` govern a task that FAILS TO START —
not an action that starts fine and later exits non-zero.** The scheduler
classified `ssh.exe` exiting 255 as `id=201 successfully completed` /
`id=102 successfully finished`. From its point of view the task did its
job and ended. There is nothing to restart, so 999 retries at PT1M is
**decorative for the only failure mode that actually occurs**.

Net effect: `fleet-tunnel` is a **boot-only** supervisor. The tunnel
comes back when the box reboots and at no other time.

### What knocked it over at 15:35

`Kernel-Power` events bracket it — `id=42` (entering sleep) 14:03:16,
`id=107` (resume) 14:04:29, `id=566` 15:33:02, and the tunnel exits
255 at 15:35:19. A Dev Box sleeps; `ServerAliveInterval=15 /
ServerAliveCountMax=2` correctly detects the dead peer and exits 255.
**ssh did the right thing. Nothing restarted it.**

That the trigger is *power* is incidental — any peer loss, relay
restart or network blip produces the identical 255-and-stay-dead.

## Why it "recovered" — it didn't, I did it by accident

The user saw 2323 answer again mid-session. That was **not** a fix. My
own diagnostic scheduled task (`tunneldiag`, SYSTEM, running the same
`ssh.exe -N -R 2323:127.0.0.1:22`) had gone resident and was squatting
the port:

```
PID=10708  ssh.exe -v -N ... -R 2323:127.0.0.1:22     <- MY diag task
PID=16352  ssh.exe -v -N ... -R 23230:127.0.0.1:22    <- MY orphaned one-shot
```

**The tell was 11434.** The real `fleet-tunnel` action carries *two*
forwards (`-R 2323` **and** `-R 11434`); my diag task carried one. So
the box presented:

```
sv:2323   SSH-2.0-OpenSSH_for_Windows_9.5     <- looks recovered
sv:11434  Connection refused                  <- proves it is NOT fleet-tunnel
```

:hard-rule: **A port answering is not the supervisor working. Check
EVERY forward the real action declares.** A partial forward set is the
cheapest possible discriminator between "the supervisor is up" and
"something else is holding the port" — and had I only probed 2323 I
would have closed this as self-healed and left a diagnostic task
supervising the fleet.

This is also the `remote port forwarding failed for listen port 2323`
trap from
[`reverse-ssh-tunnel-lifecycle.md`](reverse-ssh-tunnel-lifecycle.md)
seen from the other side: with a squatter in place, restarting the real
task would have exited 255 immediately under `ExitOnForwardFailure=yes`
— i.e. the recovery would have *looked* like the original fault.

## Recovery, in the order that works

```powershell
schtasks /end /tn tunneldiag ; schtasks /delete /tn tunneldiag /f   # 1. remove squatters
Get-CimInstance Win32_Process -Filter "Name='ssh.exe'" |
  Where-Object { $_.CommandLine -match 'relay2.key' } |
  ForEach-Object { Stop-Process -Id $_.ProcessId -Force }           # 2. kill orphan clients
Stop-ScheduledTask  -TaskName fleet-tunnel
Start-ScheduledTask -TaskName fleet-tunnel                          # 3. the REAL supervisor
```

Order is load-bearing: step 3 before step 2 dies on
`ExitOnForwardFailure`.

Verified after, from the WSL host — **per-box rows, never a fleet
verdict** (R-FLEET):

```
helixwin relay:2323  SSH-2.0-OpenSSH_for_Windows_9.5   login=cpc-bazho-doabl\nx
C01win   relay:2301  SSH-2.0-OpenSSH_for_Windows_9.5   login=cpc-bazho-rp0df\nx
C02win   relay:2302  SSH-2.0-OpenSSH_for_Windows_9.5   login=cpc-bazho-pmbmn\nx
sv:11434 -> HTTP /v1/models = 200                      (both forwards live)
PID=12132 ssh.exe -N ... -R 2323:127.0.0.1:22 -R 11434:127.0.0.1:11434
```

## C01 and C02 are latently exposed — same definition, same gap

Measured, not assumed:

| box | MultipleInstances | RestartCount | Interval | Triggers | LastRunTime |
|---|---|---|---|---|---|
| helix | IgnoreNew | 999 | PT1M | BootTrigger | 2026-09-10 16:10 |
| C01   | IgnoreNew | 999 | PT1M | BootTrigger | 2026-09-10 06:20 |
| C02   | IgnoreNew | 999 | PT1M | BootTrigger | 2026-09-08 05:35 |

C01/C02 are up only because their tunnels have not been dropped yet —
C02's has held since 09-08. **They carry the identical defect.** helix
surfaced first because it slept; it is not a helix-specific fault, and
fixing it on helix alone would leave 31 boxes one sleep away from the
same outage.

## The fix — APPLIED and PROVEN DESTRUCTIVELY, 2026-09-10 16:19–16:26

A boot trigger cannot supervise a long-lived client. Options considered:

1. **Add a repeating trigger** alongside the boot trigger.
   `MultipleInstances=IgnoreNew` already makes a re-launch a no-op while
   the tunnel is healthy, so the tick is self-limiting and needs no
   state. Smallest change; keeps one task. **CHOSEN.**
2. **Wrap the action in a relaunch loop** (`cmd /c :loop & ssh ... &
   timeout 60 & goto loop`) so the *action* never exits. Rejected: it
   re-introduces a clock, and `ExecutionTimeLimit=PT0S` then hides a
   wedged client forever.
3. **`autossh`** — rejected earlier on helix for exactly the reason this
   document exists: it was parented to `emacs --daemon` and did not
   survive reboot.

Applied on all three live boxes:

```powershell
$t1 = New-ScheduledTaskTrigger -AtStartup
$t2 = New-ScheduledTaskTrigger -Once -At (Get-Date).Date `
        -RepetitionInterval (New-TimeSpan -Minutes 1)
Set-ScheduledTask -TaskName fleet-tunnel -Trigger @($t1,$t2)
```

`Set-ScheduledTask -Trigger` REPLACES the trigger array, so the boot
trigger must be re-supplied in the same call or it is silently dropped.
Verified after, on each box:

```
trig=MSFT_TaskBootTrigger  enabled=True  rep=
trig=MSFT_TaskTimeTrigger  enabled=True  rep=PT1M   start=2026-09-10T00:00:00+00:00
principal=SYSTEM  MI=IgnoreNew
```

### The destructive proof (helix)

A fix for "it never restarts" is only worth the words if the restart is
observed. So the tunnel was killed and then **nothing was done**:

```
16:19:57  Stop-Process PID=12132 (the live tunnel)
16:19:58  sv:2323 -> Connection refused          (confirmed down)
          ... no recovery action taken ...
16:20:02  ssh.exe PID=19756 respawned BY THE TASK   (5 seconds)
16:23:01  LastTaskResult = 0x800710E0 = SCHED_E_TASK_ALREADY_RUNNING
16:26     sv:2323  -> SSH-2.0-OpenSSH_for_Windows_9.5
          sv:11434 -> /v1/models = 200
          ssh helixwin -> cpc-bazho-doabl\nx
```

Two things are proven at once, and the second matters as much as the
first:

- **It self-heals.** 5-second worst case, versus "never, until reboot".
- **The tick does not churn a healthy tunnel.** `0x800710E0` at 16:23 is
  Scheduler *refusing* to start a second instance — `IgnoreNew` doing
  its job. The 1-minute interval costs one refused launch per minute and
  never touches a live connection. C01/C02 confirm this from the other
  direction: after the same edit their tunnel PIDs were **unchanged**
  (C01 PID=4452 from 06:20, C02 PID=3644 from **09-08**), i.e. adding
  the trigger did not restart anything that was already working.

:trap: **`0x800710E0` in `LastTaskResult` reads like a failure and is
the success signal here.** On a healthy box the *steady state* of this
task is a refused launch every minute. Do not "fix" it.

Still to do: roll to the remaining 28 boxes as they are provisioned —
`bin/provision.ps1` must register both triggers so a new box is never
born with the boot-only definition.

:trap: **`Restart-Service sshd` is still not the tool here.** It kills
the Windows leg *and* the tunnel-carrying session. Restart the **task**.
Nothing in this incident was an sshd fault.

## Rules earned

1. **`RestartCount` does not restart a process that exits non-zero.** It
   covers start failure only. A supervisor whose action can exit needs a
   trigger that fires again, not a retry count.
2. **`id=201 "successfully completed ... return code 255"` is a FAILURE**
   wearing the word *successfully*. Read the return code, not the verb.
3. **Probe every forward the action declares.** One healthy port proves
   one healthy port.
4. **Delete your diagnostic tasks before concluding.** A resident probe
   is indistinguishable from a recovery until you check what it is
   missing — and it will happily "supervise" the fleet for weeks.
5. **A one-box defect in a shared task definition is a 31-box defect.**
   Check the siblings before scoping the fix.

## Postscript — a probe that reported a healthy box as dead (twice)

While verifying the fix, `C02win` returned an EMPTY login twice while
`helixwin`/`C01win` answered. That reads as "C02 is down" and it was
wrong both times. The box was healthy throughout:

```
ssh C02win 'cmd /c whoami'   ->  cpc-bazho-pmbmn\nx   rc=0
```

Two separate defects in my own probe, both silent:

1. **`cmd /c whoami & hostname` backgrounds the command.** C02's default
   sshd shell is **PowerShell**, not `cmd`. There `&` is not a command
   separator — it is the background-job operator, so the box helpfully
   returned a job table (`Id 1 Job1 BackgroundJob Running`) and the
   answer never came:

   ```
   Id  Name  PSJobTypeName  State    ...  Command
   1   Job1  BackgroundJob  Running  ...  cmd /c whoami
   ```

2. **A bare `whoami` under PowerShell is slow enough to race a short
   timeout.** PowerShell startup put it past a 30 s budget that `cmd`
   comfortably met, so the tail was empty with no error.

:hard-rule: **DO NOT ASSUME THE REMOTE SHELL.** `DefaultShell` is a
per-box registry setting and it is NOT uniform across this fleet. Wrap
every Windows probe in an explicit interpreter (`cmd /c ...` or
`powershell -NoProfile -EncodedCommand ...`) and never use a bare `&`,
`&&` or `|` and expect one meaning on both.

:trap: **An empty result is not a measurement.** Both readings were
indistinguishable from a dead box, and in a session that had just spent
an hour on a genuinely dead tunnel, "C02 is down too" was the *expected*
answer — which is exactly when a false positive gets believed. R-MEASURE
applies to the PROBE as much as the target: if a command returns nothing,
prove the command works before concluding anything about the box.

This is the same failure class as the `-R 2323`-only squatter above: a
plausible wrong answer produced by an instrument, not by the system.
