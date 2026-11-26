# A reverse tunnel that outlives its own process: the ControlMaster orphan

Measured 2026-09-22 on c01 (`CPC-bazho-RP0DF`) against the `sea` relay
(43.106.59.17:21198), while designing plan 24's tunnel unit.

**Anyone writing an `ssh -R` service in this repo will hit this.** It cost
several probes during authoring and it produces a *plausible wrong answer*,
which is the worst failure class.

## The symptom

```bash
ssh -f -N -o ExitOnForwardFailure=yes -R 22999:127.0.0.1:2200 sea
# ... later ...
ps -eo pid,args | grep '[-]R 22999'     # NOTHING. No tunnel process.
ssh sea 'ss -ltn | grep 22999'          # STILL LISTENING.
ssh -J sea -p 22999 root@127.0.0.1 hostname
# CPC-bazho-RP0DF     <- and traffic still flows through it
```

A tunnel with no process, serving correctly.

## The cause

This repo's `~/.ssh/config` opens with a `Host *` block containing:

```sshconfig
Host *
     ControlMaster auto
     ControlPath ~/.ssh/cm-%r@%n
```

`sea` inherits it — confirm with `ssh -G sea | grep controlmaster`.

So `ssh -f -N -R ...` never dialled its own connection. It **attached to the
existing multiplex master** and asked it to open the remote forward. The
`-f` client then exited, having handed the forward to a process that was
never part of the command:

```bash
ssh -O check sea
# Master running (pid=4100025)      <- the real owner of the forward
```

The forward's lifetime is the *master's*, not the client's.

## Why it matters for a supervised unit

A systemd unit (or any supervisor) watches a PID. Under this default:

- the service process exits, so systemd sees **dead** and restarts;
- the port on the relay is **still held** by the orphaned master;
- the restart either collides (`ExitOnForwardFailure` -> exit 255) or,
  worse, **silently reuses a forward it does not own and cannot kill**.

Either way `systemctl is-active` and a dial-back both look healthy while
nothing in the supervision chain actually controls the tunnel. Restarting
the unit does not restart the transport.

## The fix

Set both, on the client, in the unit's `ExecStart`:

```
-o ControlMaster=no
-o ControlPath=none
```

`ControlMaster=no` still *joins* an existing master if a ControlPath is
configured — so `ControlPath=none` is not redundant, it is what forces a
genuinely private connection.

## Measured, before and after

| flags | kill the client | port on `sea` |
|---|---|---|
| repo defaults (`ControlMaster auto`) | client gone from `ps` | **still LISTENING**, still serving |
| `ControlMaster=no` + `ControlPath=none` | client gone | **RELEASED within 3 s** |

The second row is what makes the process supervisable: the port's lifetime
now equals the service's lifetime.

## Positive control (R-MEASURE)

"The port disappeared" is ambiguous between *released* and *my probe broke*.
Pair it with a listener that must still exist:

```
ss -ltn | grep 22999   -> RELEASED     <- the result under test
ss -ltn | grep -c 21198 -> 2           <- CONTROL: probe can still see ports
```

## Related trap: the duplicate claimant

A fixed reverse port has exactly one owner. Measured on the same host:

```
first  -R 22999 (port free)  -> rc=0, forward established
second -R 22999 (port held)  -> rc=255
   "Error: remote port forwarding failed for listen port 22999"
```

That clean 255 **only happens with `ExitOnForwardFailure=yes`**. Without it
the loser stays alive forwarding nothing — and reads as healthy to every
probe that checks process liveness instead of the forward. Keep it set;
it is what makes `Restart=always` safe rather than a way to stack ghosts.

## Related: the server will not help you

`sea` runs `clientaliveinterval 0` (`sshd -T | grep clientalive`), so the
**server never notices a dead client**. Liveness is entirely the client's
job:

```
-o ServerAliveInterval=15 -o ServerAliveCountMax=2      # 30 s to detect
```

Those are the values the long-stable C01/C02 Windows tunnels used
(`bin/fleet-tunnel-task.ps1:221-222`). Do not invent different ones: the
observed "days without a broken tunnel" is evidence for *these* numbers.

## See also

- `bin/sea-tunnel-install.sh` — the unit that encodes all of the above
- `reverse-ssh-tunnel-lifecycle.md` — why the supervisor, not autossh, was
  the variable that made C01/C02 stable
- `fleet-tunnel-restartcount-is-decorative.md` — a supervisor that looked
  like one and was not (6.5 h outage)
