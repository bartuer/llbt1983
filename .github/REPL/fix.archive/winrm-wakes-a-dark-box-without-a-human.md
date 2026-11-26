# WinRM wakes a rebooted box — the fourth mechanism the limit did not test

**MEASURED 2026-09-24.** `bootstrap.checklist.md` records, and tells you
not to re-measure:

> No no-human path back into a rebooted box whose owner never logs in
> (`fleet-wsl-boot` is a `<LogonTrigger>`).

That conclusion is **correct about the three mechanisms it tested** and
**wrong as a general claim**. There is a fourth, it was already open on
these boxes, and it recovered two dark machines with no RDP and no human.

## What was tested then, and why each failed

| mechanism | result | why |
|---|---|---|
| scheduled task via S4U | `Access is denied` at register | Windows cannot mint an S4U token for an Entra-only account |
| ssh as the human | `Invalid user` | same S4U call from the other side — `Win32-OpenSSH#1787` |
| write the human's profile | files land, hive never loads | WSL registers in `HKCU\…\Lxss`, loaded only at interactive logon |

All three try to *become the human*. That is the shared assumption, and
it is what made "no path" look like a property of the box.

## The fourth: WinRM is already open, peer-to-peer

```
10.30.5.75 :5985  OPEN     <- provisioned box
10.30.5.73 :5985  OPEN     <- the dark box
```

It is not a logon, so the `<LogonTrigger>` problem does not apply. And
it already runs as the right identity — measured on the target:

```
whoami = FAREAST\bazhou     admin = True
```

## The recovery, in two steps — and they are two, not one

```
peer --WinRM--> Start-Process wsl.exe -d Ubuntu -- /bin/true   -> vmwp=1
peer --WinRM--> wsl.exe -d Ubuntu -u root systemctl start ssh  -> :2200 up
```

:trap: **`vmwp=1` IS NOT REACHABILITY.** After step 1 the VM is running
and `:2200` is **still dark** — the distro boots but systemd has not
started `ssh`. A check that stops at `vmwp` reports success on a box
nothing can reach. Grade the **port**.

Scripted as `bin/wsl-wake.sh`, idempotent (an already-up box is a
no-op), and it grades the port rather than the commands' `rc` — both
`Invoke-Command`s return 0 while the distro is still mid-boot.

Recovered C06 (`10.30.5.73`) and C07 (`10.30.5.72`) from fully dark to
`ssh c06` answering.

## Does this violate R-NORELAY? No — checked against the rule

The five prohibitions are: an outbound `ssh -R`; `New-LocalUser` for a
shared account; installing `OpenSSH.Server`; a `fleet-tunnel` task; a
task named `fleet-wsl-*`. This script does none:

- **no tunnel** — the hop is peer-to-peer on the 10.30 mesh, the
  sanctioned path;
- **no account** — WinRM authenticates as the signed-in human, which is
  R-IDENTITY's *requirement*;
- **installs nothing** — `:5985` was already open;
- **registers no task** of any name.

`rules-audit.sh` stays at 17 PASS with the script present.

## :trap: THE REAL TEMPTATION IS THE SCHEDULED TASK, AND THE RULE BANS IT

A dark box makes "just add a boot task" look obviously correct. The
survey that found the cause shows why it is not:

```
C01-C05   fleet-vm-boot=Running     vmIdleTimeout=-1
C00/C08/C17   no task               vmIdleTimeout=-1
C06/C07       no task               vmIdleTimeout MISSING   <- went dark
```

The discriminator is **not** the task. C00, C08 and C17 have no task and
stay up; C06 and C07 lack the *config*. And R-NORELAY names the
sanctioned keepalive explicitly:

> The VM is kept alive by `vmIdleTimeout=-1` plus an in-distro systemd
> unit — **not** a Windows scheduled task, which binds the VM's lifetime
> to an account and reports 267011 the moment the owner logs off.

`fleet-vm-boot` on C01–C05 is a **pre-rule survivor** (the permitted
`fleet-vm-*` name, not the banned `fleet-wsl-*`). A new box must get the
config + systemd route.

This is exactly the reassembly R-NORELAY warns about — *"a box is
unreachable, so you add a tunnel; the tunnel needs an account…"*. The
fix for a dark box is `vmIdleTimeout=-1`, not a task.

## The limit that remains

WinRM is open on **provisioned** boxes only:

```
10.30.5.75 :5985 OPEN     10.30.5.73 :5985 OPEN
10.30.10.51 :5985 dark    <- C16, Running in Azure, no fleet surface yet
```

So this wakes a box that was *once* provisioned and has gone dark. It is
not a bootstrap path for a box that never was.
