# WinRM vs the Dev Center API — they are not substitutes, and the split is power state

Asked directly: *"what will WinRM leave? faster than devcenter API but can
configure the wsl?"* Both halves are yes, and the reason they still cannot
replace each other is worth writing down.

## What WinRM leaves behind: nothing

This is the R-NORELAY-relevant part. `wsl-wake.sh` uses WinRM and installs
**no account, no scheduled task, no tunnel, no service**. `:5985` was
already open on the provisioned boxes; it authenticates as the signed-in
human (measured `whoami=FAREAST\bazhou admin=True`). Each call is a
transient session that ends when the command returns.

**That cleanliness is also its limit.** A distro started over WinRM is
bound to that transient network logon (type 3) and dies with it — which is
why WinRM can wake C06/C07 but cannot make them *stay* up.

## Measured comparison

| | WinRM `:5985` | Dev Center API |
|---|---|---|
| latency | **~112 ms** | 30 s+ per call; minutes to wake |
| reaches | Windows tier, in-guest | the fabric only |
| can configure WSL | **yes**, arbitrary commands | **no** |
| requires | box **Running** | works when **Stopped/Hibernated** |
| leaves behind | nothing | nothing |

The API knows power states and nothing else — it cannot see inside the
box. WinRM can run `quser`, read `.wslconfig`, start the distro, install a
systemd unit. Completely different capability, not a faster version of the
same thing.

## The rule: pick by MEASURED power state, never by guess

    Hibernated / Stopped  ->  fleet.py start   (no software is running;
                              WinRM has nothing to talk to)
    Running, :2200 dark   ->  wsl-wake.sh      (Windows tier answers;
                              the distro is what died)

`bin/fleet-wake.sh` implements exactly this and reads the state first.
Sending a hibernated box to WinRM dials a machine that is not there;
sending a running box to the control plane is a no-op because it is
already `Running`.

## Port-open is NOT usable — and it varies by region

Measured 2026-09-24/25:

| scope | `:5985` | `Invoke-Command` |
|---|---|---|
| same project (C06/C07 from m08) | open | **works** |
| cross-project (C10 from m08) | open | **"Access is denied"** — creds are project-scoped |
| japaneast (cj01, cj10, cj11) | **dark fleet-wide** | unavailable |

So three distinct failure modes hide behind "WinRM didn't work". The
japaneast row is why **cj11 is unrecoverable**: it has no WinRM door at
all, and every other route is closed too (S4U refused for an Entra
principal, `runAs=Admin` is LOCAL SYSTEM which WSL rejects, `runAs=User`
parks forever). See `a-clean-box-with-no-boot-task-cannot-be-restarted.md`.

## Where WinRM is uniquely correct: diagnosing a DYING box

MEASURED 2026-09-25, and I nearly shipped the wrong conclusion from it.
Reading `/mnt/c/Users/*/.wslconfig` **through the distro** on C06 returned
EMPTY — which reads as "something wiped the config" and points straight at
a fix. Re-read the same file over WinRM:

    C06  EXISTS=True LEN=53 BODY=[[wsl2] networkingMode=mirrored vmIdleTimeout=-1 ]

The file was always correct. The empty read was the **distro dying
mid-command**, so the shell producing the output vanished.

> **Never diagnose a dying box with a probe that runs inside it.**

WinRM outlives the distro it is inspecting. On a box that dies within 60 s,
it is the only probe whose answer can be trusted — and the 112 ms latency
means it usually returns before the window closes.
