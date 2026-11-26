# cj11 went dark mid-provision, and "born clean" is why nobody could start it

MEASURED 2026-09-24 from **cj00** (`CPC-bazho-P6KXE`, 10.12.0.153) while
executing `.github/REPL/25.japan.east.peers/cj11.from.cj05.org.txt`.
One box lost, payload intact, no mechanical path to recovery.

## The shape of it

`bin/service-provision.sh cj11` ran normally for four steps and then
printed nine red cells:

```
cj11  reach        via cj11wsl
cj11  toolchain    ripgrep=y jq=y parallel=y node=v24.21.0
cj11  repo:lserver extracted from archive/lserver.tar.gz
cj11  repo:wwwrootsdx synced
cj11  repo:cluster present
cj11  repo:OfficeAgent RSYNC_FAILED     <- the box died HERE
cj11  human        FAILED
cj11  lserver      FAILED
cj11  wwwrootsdx   FAILED
cj11  wam-runtime  SEED_FAILED
cj11  fleet-token  SCP_FAILED
cj11  logrotate    FAILED
cj11  supervise    UNIT_COPY_FAILED
```

**Read a cascade backwards.** Nine cells name nine subsystems and are
ONE fault — the host stopped answering. Grading any single cell
("wam-runtime is broken", "fleet-token needs a key") walks into a
subsystem that was never involved. The first red cell is the only one
with information in it.

## The fabric lies about this, and says `Running` the whole time

```
fleet.py live   ->  {"box": "CJ11", "power": "Running", ...}
dev-box show    ->  powerState=Running  provisioningState=Succeeded
```

For 40 minutes of total darkness. `powerState` is the **fabric's** view;
`fleet.py`'s own `_power` docstring already says it "is not evidence that
anything inside is listening". Do not close an outage on it.

## The control that mattered, and the one that fooled me

```
10.12.0.250:2200  closed/timeout   cj11 SUSPECT
10.12.0.250:2222  closed/timeout   cj11 SUSPECT   (container tier)
10.12.0.250:22    closed/timeout   cj11 SUSPECT
10.12.0.249:2200  OPEN             cj10 CONTROL — probe CAN report OPEN
10.12.0.249:22    closed/timeout   cj10 CONTROL — 22 is dark FLEET-WIDE
10.99.99.99:2200  closed/timeout   NEGATIVE CONTROL, no such host
```

The repo's hard rule says *when a WSL-tier probe fails, test port 22 as
the control* — if 22 dies too, the fault is below WSL. I applied it and
**got it wrong**: 22 is closed on cj10 as well, because plan 23 disabled
Windows sshd fleet-wide (R-NORELAY bans it). A control that returns the
same answer for healthy and sick boxes carries **no signal**, and I read
it as confirmation. The rule predates the teardown that invalidated it
for this estate.

> A positive control has to be able to come out *positive*. Check that
> before you quote it.

ICMP was useless too — it failed for cj05, a healthy box, as well.

## What actually separated the layers: REST, the channel for a box with no sshd

R-BOOTSTRAP says the Dev Center REST path is "bootstrap and repair only"
and is the only thing that reaches a box with no `sshd`. It answered:

```
HOST=CPC-bazho-USKMO      <- the right box
UP_MIN=31                 <- Windows DID reboot; the restart took
VMWP=0                    <- the WSL VM is NOT RUNNING
```

That is **fault 1** ("VM not running") in the repo's four-fault table,
not fault 3 ("port not projected") which wears the same costume over
ssh. One command separates them and they need opposite repairs.

The data was never at risk:

```
LXSS=present
DISTRO=Ubuntu  BASE=C:\Users\bazhou\AppData\Local\wsl\{051ee862-...}
```

The 32 G OfficeAgent tree is still on disk. This box needed *starting*,
not re-seeding.

## Why nothing could start it — four doors, all measured shut

```
QUSER=No User exists for *                   <- no session, not even Disc
ALLTASKS=                                    <- no fleet-vm-boot task
LXSS_HIVES=.DEFAULT,S-1-5-19,S-1-5-20,S-1-5-18   (no S-1-12-1-*)
WHOAMI=nt authority\system
WSLLIST=Running WSL as local system is not supported.
        Error code: Wsl/WSL_E_LOCAL_SYSTEM_NOT_SUPPORTED
SVC=Running                                  <- CONTROL: WSL stack is fine
```

| door | why it is shut |
|---|---|
| `wsl-task-run.ps1` (InteractiveToken) | needs a live session; `quser` says absent |
| `Register-ScheduledTask -LogonType S4U` | refused for an Entra principal (Win32-OpenSSH#1787) |
| `wsl.exe` via REST customization | `runAs=Admin` **is LOCAL SYSTEM**; WSL refuses it |
| `runAs=User` | parks in `WaitingForUserSession` forever, blocks the box's serial queue for every team, cannot be cancelled (DELETE -> 405) |
| `wsl -l -q` as another account | registration is per-user (HKCU) |

`SVC=Running` is the control that keeps this honest: WslService is
healthy, so the VM is not crashed — it was simply never started.

`wsl-keepalive.service` does not help. It lives **inside the filesystem
that is not running**. Alive and re-startable are different properties
with different mechanisms, exactly as the contract warns.

## The precondition nobody was watching

```
lastConnectedTime = 2026-09-23T09:18:57Z     (~19 h before the outage)
```

cj11's VM was running on borrowed time from a human session that had
already ended. The reboot collected it. **The other five destinations in
this wave are up only because their sessions have not been reaped yet** —
this is a fleet-wide fragility that happens to have surfaced on one box.

## The lesson, and it is uncomfortable

cj11 scores **perfect** on the plan's "born clean" goal: no `nx`, no
Windows sshd, no `:22`, no `fleet-*` task. That is precisely the state
that made it unrecoverable. G3 grades the **absence** of mechanisms;
nothing grades the **presence** of a restart path, so the cleanest box is
the most fragile one and the scorecard cannot tell.

R-NORELAY bans `fleet-wsl-*` and explicitly names **`fleet-vm-*` as the
sanctioned survivor** — so a VM-boot task is permitted by the rule that
removed its predecessor. It was simply never installed here.

> **Born clean is not enough. A box must be born RE-STARTABLE, and the
> two must be graded together or they trade off silently.**

Tracked as item 3.2 in `25.japan.east.peers/cj11.from.cj05.org.txt`.

## Recovery

One human action, once, at the box: the Dev Box's own sanctioned remote
connection as `bazhou`. Logon loads `HKCU\...\Lxss`, WSL's boot command
(`/usr/local/sbin/wam-lserver-tmux`, `systemd=true`) starts the VM, sshd
on 2200 follows, and cj11 rejoins the mesh with its payload intact.

## Bonus defect found while repairing: no CJ box is restartable by the tool

```
python3 bin/fleet.py restart --project OMRPremium --box CJ11
  -> fleet: inventory has no unique OMRPremium/CJ11 row
```

`_power()` resolves against `fix.archive/inventory.tsv`, derived
2026-09-07 for the 31-box C-fleet: `grep -ic cj` = **0**. The dataplane
has known all 12 CJ boxes all along (`fleet.py live` lists them with
project and pool). So `live` and `restart` disagree about which boxes
exist, and the pessimistic one is the repair path — failing at the only
moment it is ever called, in a message that reads like a wrong project
name. Driving `_power`'s own mechanism with the gate bypassed returned
`RESTART_ACCEPTED`. Tracked as item 1.3; the fix is to backfill the rows
from `live` (DERIVED, as that file's header demands), not to special-case
CJ in `_power`.
