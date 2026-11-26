# What actually holds a WSL distro up: a Windows-side `wsl.exe` client

MEASURED 2026-09-25 ~18:05Z on every box reachable from cj10: cj00, cj06,
cj07, cj10 (OMRBasicDevBox, stopOnDisconnect Disabled) and helix.  The
collector reads Windows (tasks, the `wsl.exe` process tree, Hyper-V and
RestartManager events, `quser`) AND the distro (`journalctl --list-boots`),
so no conclusion rests on a probe that runs inside the thing it grades.

## The holder on each long-lived box

| box   | distro up since (UTC) | oldest `wsl.exe` holder, parent               | held for |
|-------|-----------------------|-----------------------------------------------|----------|
| cj00  | 09-23 06:47           | WindowsTerminal.exe, opened 09-23 06:47       | 2.5 d    |
| cj06  | 09-23 07:15           | WindowsTerminal.exe, opened 09-23 07:15       | 2.5 d    |
| cj07  | 09-23 06:48           | WindowsTerminal.exe, opened 09-23 06:48       | 2.5 d    |
| cj10  | 09-23 06:50           | WindowsTerminal.exe, opened 09-23 06:50       | 2.5 d    |
| helix | 09-10 09:51           | com.docker.backend.exe (Docker Desktop), 09-10| 15 d     |

On the four cj boxes the distro's current boot starts at the SAME SECOND as
a Windows Terminal Ubuntu tab.  A human opened that tab and then
disconnected RDP (`quser`: `Disc 2+08:16`), and the tab still runs inside
the disconnected session.  On helix, Docker Desktop's WSL integration holds
`wsl.exe -d Ubuntu sh` open, and has done since 09-10.

`fleet-vm-boot` (svchost.exe -> `wsl.exe ... sleep infinity`) is present on
all five, but its `wsl.exe` only started at **09-25 17:36Z** (17:39Z on
helix), when plan 31 item 2.3 re-registered it.  That is 30 minutes of
holding, next to 2.5-15 days for the other holders.  It uses the SAME mechanism as the
two proven holders, so it is expected to work.  It has not been proven over
days yet.

## What killed the distro before that

On all four cj boxes the previous boot ended at 09-23 06:24-06:26 with:

    RestartManager 10002  Shutting down application or service 'WSL Service'
    Hyper-V 18508         '<vm>' was shut down by the guest operating system
    journal               systemd-poweroff.service ... Journal stopped
    RestartManager 10003  Restarting application or service 'WSL Service'

This is cause 5 (the MDE-for-WSL update restarting WslService).  The service
came back 15 s later, and the distro did NOT.  It stayed dark for 22-50
minutes, until a human opened a terminal.  `wsl-keepalive.service` was
active and enabled throughout, and it neither prevented this nor restarted
the distro.  That is the expected behaviour for an in-distro unit.

## Why `vmIdleTimeout=-1` + `wsl-keepalive` never were the answer

WSL has TWO idle timers (https://learn.microsoft.com/en-us/windows/wsl/wsl-config):

    [wsl2]    vmIdleTimeout        default 60000  -- the VM
    [general] instanceIdleTimeout  default 15000  -- the DISTRO; -1 disables

The fleet only sets the first.  No file in this repo mentioned
`instanceIdleTimeout` before this note.
:HYPOTHESIS (docs + fit, NOT measured here): WSL treats a distro with no
attached Windows client as idle, whatever runs inside it, and shuts it
down ~15 s after the last client leaves.  It fits c06/c07: `vmIdleTimeout=-1`
set, `wsl-keepalive` active, distro dead within 60 s, and the journal
showing WSL's own `InitTerminateInstanceInternal` poweroff.  It also fits
this table: every long-lived distro has a client.  Plan 23 item 9.2 is
the test that confirms or refutes it.

## The ranking, by evidence

1. **A long-lived Windows `wsl.exe` client.**  PROVEN, 2.5 d x4 and 15 d x1.
   `fleet-vm-boot` is the unattended form: it is started at logon and after
   a WslService restart.  Keep it.
2. **`[general] instanceIdleTimeout=-1`.**  DOCUMENTED, UNTESTED on this
   fleet.  If it holds, it is the zero-task way to keep a RUNNING distro up
   (plan 23-D6's target).  It can never START a distro after cause 5 or a
   reboot, so on its own it does not replace the task's triggers.
3. **`vmIdleTimeout=-1`.**  Necessary for the VM tier, cheap, keep it.
4. **`wsl-keepalive.service`.**  Never observed holding a distro on its own
   (c06/c07 0/6).  It is a deletion candidate once 1 or 2 is proven
   (plan 31 5.2a).

Neither ranking touches cause 2 (pool stopOnDisconnect hibernates the whole
Dev Box).  See `hibernation-follows-pool-stopondisconnect.md`.
