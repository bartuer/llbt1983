# Cross-region scan-surface sweep — 18 of 29 boxes measured CLEAN

`bin/scan-surface-check.sh` over every box in `fleet-ips.json`, 2026-09-25.
This is the plan-23 acceptance question asked of the BOX, not the repo:
**what would a security scanner find?**

## Result

    BOX      FLEET-TASKS  TUNNEL-PS1  NX-ADMIN  WIN-SSHD  RELAY-PS1
    c09..c13 none         gone        gone      absent    0     (5 boxes)
    cj00..cj10 none       gone        gone      absent    0     (11 boxes)
    helix    none         gone        gone      Stopped   0
    ---------------------------------------------------------------
    18 boxes answered, 18 CLEAN on all five columns.

    c00 c01 c02 c03 c04 c05 c06 c07 c08 c17 cj11   (unreachable)

The 11 unreachable are dark at the TRANSPORT (`/dev/tcp :2200` refused on
11/11), not failing the probe — so they are **unmeasured, not clean**.
R-FLEET: 18 rows, no fleet verdict.

## What each column asserts

| column | meaning |
|---|---|
| `FLEET-TASKS` | `Get-ScheduledTask -like 'fleet-*'` — the scan's actual target |
| `TUNNEL-PS1` | `C:\Users\Public\fleet-tunnel-task.ps1` — the task's ExecutePath |
| `NX-ADMIN` | the shared local admin the investigation asked us to remove |
| `WIN-SSHD` | the `:22` listener |
| `RELAY-PS1` | deployed `.ps1` matching `tunnel\|relay\|ssh -R\|autossh` |

## THE FLEET CAME UP MID-SWEEP — the graph was stale

`bin/fleet-connection.json` said **5 reachable**; the sweep reached **18**.
Not a contradiction — the boxes genuinely started between the two
measurements (cj01:2200 was refused at 15:03 and OPEN at 06:5x). Re-running
`fleet-connect.py` moved helix's view 5/28 -> 17/28.

:trap: **A REACHABILITY EDGE IS A MEASUREMENT WITH A SHELF LIFE.** This is
the staleness case `fleet-route.sh` warns about at one hour, arriving for
real: a sweep scoped by `-b up` off the old graph would have probed 4 boxes
and reported a tidy clean fleet while 14 more were up and unasked.

## FOUR FALSE READINGS, THREE OF THEM FALSE-CLEAN

Recorded because every one of them produced a plausible, quiet wrong answer
on the exact question the check exists to settle:

1. **bare `powershell.exe` is not on the distro PATH** — empty output,
   rendered `(unreachable)`. A dirty box would read as absent.
2. **`-Command "<inline>"` does not survive the trip** — local shell -> ssh
   -> remote bash -> powershell. EMPTY on 4/4 while `-File` returned real
   data from the SAME boxes. Write the probe as a file.
3. **the probe counted ITSELF** — it contains the word `tunnel` because it
   TESTS for the tunnel script, so every clean box reported `RELAY-PS1=1`.
   The one false-DIRTY of the four.
4. **the wrong TIER answers silently** — already on record in
   [`fleet-tunnel-audit-asks-the-container.md`](fleet-tunnel-audit-asks-the-container.md):
   `fleet.py tunnel` dispatched to the bare alias, hit the Azure Linux
   container, and printed `NO fleet-tunnel TASK` on 5/5 boxes that all had
   the task and were serving traffic. This probe therefore returns
   `$env:OS` and prints **`WRONG-TIER`** rather than a clean row when the
   answer did not come from Windows. Verified the tiers disagree as they
   must: distro `Linux CPC-bazho-P6KXE`, Windows `Windows_NT CPC-bazho-P6KXE`.

Mutation-tested end to end: a relay-mentioning `.ps1` planted on helix
moved `RELAY-PS1` 0 -> 1, and removing it returned 0.

## Bearing on retiring `bin/fleet-tunnel-task.ps1`

The deployed artifact is **gone on 18/18 measured boxes** and no box carries
a `fleet-*` task. That is the evidence retirement needs — but it covers 18
of 29, and the 11 dark boxes are exactly the southeastasia estate where the
relay originally lived. Re-run this sweep when they answer.
