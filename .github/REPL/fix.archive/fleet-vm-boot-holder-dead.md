# fleet-vm-boot did not bring WSL back on c06 c07 c09 (2026-09-29)

MEASURED 2026-09-29 ~15:15Z from c02.  Times in the table are box-local
(UTC+8), the journal times are UTC.

## Symptom
The MDE plug-in for WSL MSI (fix.archive/wsl-poweroff-mde-plugin.md) powered
WSL off on 27 boxes.  24 came back within ~30 s.  c06, c07 and c09 stayed dark
until a human opened Windows Terminal (the running wsl.exe's parent is
WindowsTerminal.exe on all three: c07 14:38Z, c06 15:01Z, c09 15:03Z).

## Fleet table (Get-ScheduledTask fleet-vm-boot + Application log)
| box                  | task    | last run    | rc     | MDE   | RM 10003 wslservice |
|----------------------|---------|-------------|--------|-------|---------------------|
| c06                  | Ready   | 09-26 01:36 | 1      | 19:46 | none                |
| c07                  | Ready   | 09-26 01:36 | 1      | 14:48 | none                |
| c09                  | Ready   | 09-26 12:39 | 1      | 17:32 | none                |
| 20 others with MDE   | Running | = MDE time  | 267009 | yes   | yes, same minute    |
| c01-04 c10 c16 cj03 cj04 cj07 | Running | 09-23..27 | 267009 | none | none         |

## What it is, and what it is not
- The ACTION works: `wsl.exe -d Ubuntu -u root --exec /bin/true` rc=0 on c05
  c06 c07 c09; default distro is `Ubuntu` on all.
- WSL did NOT need the holder to stay up: journal boot -1 ran 09-24 -> 09-29
  on all three, through the 09-26 holder death.  The holder only matters as
  the RESTART path.
- Two independent faults stacked:
  1. the holder wsl.exe exited rc=1 after the 09-26 re-register (c06 c07
     01:36, c09 12:39) and nothing re-ran it: the only triggers are logon and
     RM 10003.  This is the "no empty wsl.exe window" the user saw on c06 c07
     c09 while c01 shows one.  The window is visible because the principal is
     LogonType=Interactive; on these 3 boxes the RDP session is ACTIVE
     (quser), on c05/c08 it is Disc.  Unconfirmed: a human closing that empty
     window gives exactly this rc and state.
  2. RM logged NO 10003 for wslservice.exe on the 3 boxes (c06/c07: only
     10010 dllhost; c09: 10010 vmwp.exe), so the event trigger never fired.
     Every recovered box logged 10003 in the MDE minute.
- Task Scheduler Operational log is disabled fleet-wide (IsEnabled=False), so
  there is no run history; LastRunTime/LastTaskResult is all there is.

## Fix (plan 50 A)
- a repeating time trigger (5 min, IgnoreNew): re-runs a dead holder and
  covers a missing 10003.  Either fault alone is then harmless.
- audit: verdict FAIL unless State=Running (today it passes a Ready/rc=1 task).
- run the holder with no console window, so it cannot be closed by hand.
- enable the TaskScheduler/Operational log so the next failure has a history.

## Side finding: helix as a jump host
c09-c13 ProxyJump helix; helix's tunnel on sea (:23023) accepts but sends no
banner (22201/22203 answer SSH-2.0).  cj00 reaches c09-c13 on :2200 directly
(`ssh -o ProxyJump=cj00 -p 2200 <ip>`); c00 does not.
