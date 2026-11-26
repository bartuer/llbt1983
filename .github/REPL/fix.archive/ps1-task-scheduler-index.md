# Which `bin/*.ps1` drive Windows Task Scheduler — and under WHICH principal

Index built 2026-09-25 (`/prg find those powershell has windows task
schedule related ones`). **7 of 14** `bin/*.ps1` touch Task Scheduler.

## The seven, by role

| script | verbs | role |
|---|---|---|
| `fleet-task-rename.ps1` | `schtasks`x8, Get x6, Unregister x2, Register | rename fleet-* tasks |
| `provision.ps1` | `schtasks`x9, Get x3, Disable | box provisioning |
| `fleet-tunnel-task.ps1` | full `New-*` quartet + Register/Start/Unregister | **authors** `fleet-tunnel` |
| `wsl-task-run.ps1` | `schtasks`x6, Get x3, Register | run a cmd in WSL (`fleet-wsl-exec`) |
| `relay-teardown.ps1` | Unregister x4, Stop, Get | **reaper** — removes only |
| `provision-human.ps1` | full `New-*` quartet + Register/Unregister | **authors** the human startup pair |
| `finish-helix-cleanup.ps1` | Get x3, Unregister | reaper (helix) |

## THE AXIS THAT MATTERS: principal, not verb count

The two "authors" look like twins by verb profile and are **opposites**:

| | `fleet-tunnel-task.ps1` | `provision-human.ps1` |
|---|---|---|
| principal | `-UserId 'SYSTEM' -LogonType ServiceAccount` | `-UserId $UserId -LogonType Interactive` |
| run level | `Highest` | `Limited` |
| trigger | `-AtStartup` (+ `-Once`) | `-AtLogOn -User $UserId` |
| task name | `fleet-tunnel` | `cluster - Human WSL Entra ID`, `… - Docker Desktop Engine` |

Grouping them as "the two task authors" — which a verb-count reading
invites — is wrong in the way that costs hours: **a ServiceAccount task
runs on a dark box; an Interactive/AtLogOn task does not run until a human
logs in.** That is precisely `LastTaskResult 267011` ("has not yet run"),
already documented in `copilot-instructions.md` and
`winrm-wakes-a-dark-box-without-a-human.md`.

Principal by script:

    fleet-tunnel-task     ServiceAccount / SYSTEM     <- runs headless
    provision             InteractiveToken
    wsl-task-run          InteractiveToken
    provision-human       Interactive (Limited)
    fleet-task-rename     (inherits; renames only)
    relay-teardown        (removes only)
    finish-helix-cleanup  (removes only)

So **only `fleet-tunnel-task` can be relied on to fire with nobody logged
in.** Four of the seven are Interactive or principal-free.

## :trap: grep says 8 files; the true count is 7

`docker-headless.ps1` matches `schtasks` — inside a `<# … #>` block, where
it documents schtasks as a **rejected** approach ("was tried on nx's SID …
returned LastTaskResult 267011"). A prose mention of an API is not a use of
it, and this repo's PowerShell carries unusually long explanatory headers,
so comment-stripping is mandatory before counting:

```bash
grep -vE '^\s*#' "$f" | grep -cEi 'schtasks|-ScheduledTask'   # still misses <# #>
```

Even that is not sufficient — `^\s*#` does not strip block comments, which
is why `docker-headless.ps1` survived the first filter and had to be read.

`no-sleep.ps1` is the mirror case: 2 "task" mentions, **zero** Scheduler
calls. It *explains* Task Scheduler's post-wake clock behaviour while using
power APIs instead. Worth reading when debugging wake, invisible to a
correct API-usage search.
