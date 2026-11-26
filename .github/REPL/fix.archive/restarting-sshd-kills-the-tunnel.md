# Restarting Windows sshd kills the reverse tunnel — and the box looks dead

Measured on C01, 2026-09-09, while probing item 9.18. Recorded because the
symptom points at the wrong layer and I chased it for six probes.

## The symptom

`ssh C01` (the WSL hop) stopped answering:

```
Connection timed out during banner exchange
Connection to UNKNOWN port 65535 timed out
```

C02 — same image, same scripts, same config — worked throughout. That
asymmetry is what made it look like a C01 defect.

## What it was NOT

Each of these was measured and cleared, in this order:

| hypothesis | measurement | verdict |
|---|---|---|
| the fleet distro was deleted | `ext4.vhdx` present, 4.06 GB, written minutes ago | alive |
| the distro lost its name | `Lxss` says `Ubuntu` on **both** C01 and C02 | not the difference |
| WSL sshd is down | `systemctl is-active ssh` → `active`, listening `0.0.0.0:2222` | healthy |
| mirrored networking broke | `eth0 10.30.2.154/17` on C01 vs `10.30.2.95/17` on C02 — same shape | not the difference |
| WSL isn't reachable from Windows | a raw `TcpClient` read from Windows returned the real banner: `SSH-2.0-OpenSSH_10.2p1` | reachable |
| `AllowTcpForwarding` was denied | identical (all commented) on C01 and C02 | not the difference |

**The distro was healthy the entire time.** Every layer inside the box
answered correctly; only the path *into* the box was broken.

## What it actually was

The reverse tunnel had died. `C01win` reaches the box through relay `sv`:

```
Host C01win
     Hostname 127.0.0.1
     Port 2301
     ProxyJump sv
```

That port on `sv` is owned by an `ssh -R` **originating on the box**,
supervised by a Windows Scheduled Task named `fleet-tunnel`
(see `reverse-ssh-tunnel-lifecycle.md`). When the tunnel dies, `sv` still
accepts the jump and the port simply never answers — which the client reports
as a **banner-exchange timeout**, i.e. as if the far-end sshd were sick.

Restarting it fixed everything in one step:

```powershell
Stop-ScheduledTask  -TaskName 'fleet-tunnel'
Start-ScheduledTask -TaskName 'fleet-tunnel'
```

```
C01win -> CPC-bazho-RP0DF     (was: nothing)
C01    -> c01wsl              (was: banner timeout)
ssh -W 127.0.0.1:22 C01win -> SSH-2.0-OpenSSH_for_Windows_9.5
```

## The part that is my fault, and the actual rule

Mid-diagnosis I ran `Restart-Service sshd -Force` on C01 to test a config
change. **That killed the Windows leg too**, and for several minutes the box
was unreachable by ssh entirely — I had removed the channel I was debugging
from.

> **`Restart-Service sshd` on a Dev Box is not a local action.** The reverse
> tunnel is an `ssh.exe` client process; restarting the *server* drops the
> established session that carries the tunnel, so the box disappears from the
> fleet until `fleet-tunnel` is restarted. Restart the **task**, not the
> service — and if you must restart sshd, restart the task immediately after.

Recovery went through the Dev Center REST path (`fleet run`), which is exactly
R-BOOTSTRAP's reason to exist: *the only thing that reaches a box with no
working ssh*. It earned its keep here.

Two guardrails that helped, both worth keeping:

- `fleet run` **refuses `runAs=User`** ("parks in WaitingForUserSession
  forever, blocks the box's serial queue for ALL teams, and cannot be
  cancelled"). It stopped me from wedging a shared queue while flustered.
- `fleet run` echoes the command into a service-side log, so the repair
  command is auditable — and is also why no secret may ever cross it.

## How to tell these apart next time, in one probe

```bash
ssh -W 127.0.0.1:22 <box>win < /dev/null   # forwards to the box's OWN sshd
```

- **banner returned** → tunnel and Windows sshd are both fine; look inside WSL.
- **nothing, and `<box>win` itself also fails** → the tunnel is dead. Restart
  `fleet-tunnel`; do not touch sshd_config.

Run it against a working box in the same breath. A single-box reading cannot
distinguish "this box is broken" from "this hop is broken" — C02 as a control
is what localised this to the path rather than the daemon.
