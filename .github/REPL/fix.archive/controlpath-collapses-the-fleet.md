# `ControlPath %h:%p` silently serves you the WRONG BOX

Found 2026-09-10 while auditing readiness for the 31-box rollout. This is a
**fleet-wide** defect with an rc=0 symptom, which makes it the worst class
of bug this repo tracks: a plausible wrong answer.

## The symptom

Probing the container tier on two boxes returned the **same container**:

```
ssh C01 -> 9b265d3a86a5   ssh host -> c01wsl
ssh C02 -> 9b265d3a86a5   ssh host -> c01wsl     <- WRONG BOX, rc=0
```

Every command aimed at C02's container was executed on **C01's**. Nothing
errored. A provisioning sweep would have reported 31 successes while
configuring one box 31 times.

## The cause — not the config you would suspect

The per-host blocks were **correct**; they differ exactly as intended:

```
Host C01   Hostname 127.0.0.1  Port 2224  ProxyJump C01wsl
Host C02   Hostname 127.0.0.1  Port 2224  ProxyJump C02wsl
```

The bug is in the `Host *` block:

```
ControlPath ~/.ssh/cm-%r@%h:%p
```

Every tunnelled host in this estate is `127.0.0.1`, and the tiers **reuse
port numbers** (2224 = container on *every* box). So `%r@%h:%p` renders
`cm-root@127.0.0.1:2224` for C01, C02, and all 31 boxes. ssh multiplexing
finds a live master socket, reuses it, and **never dials the ProxyJump at
all** — the second box is served the first box's session.

`ProxyJump` is not consulted on a mux hit. That is why a correct per-host
block cannot save you.

## The control that proves it

Force distinct sockets and the boxes separate immediately:

```
ssh -o ControlPath=/tmp/cm-test-C01 C01 -> 9b265d3a86a5
ssh -o ControlPath=/tmp/cm-test-C02 C02 -> 86e93895835a
```

Two different containers. **The estate was healthy the whole time; the
probe was lying.** Same shape as the two false REDs in 9.18 — measure the
measuring tool before believing a fleet verdict.

## The fix

```
ControlPath ~/.ssh/cm-%r@%n
```

`%n` is the **alias you typed**, which is unique per box by construction.

Verified after the change:

| alias | container | its `ssh host` |
|---|---|---|
| C01 | `9b265d3a86a5` | `c01wsl` |
| C02 | `86e93895835a` | `cpcbazhopmbmnwsl` |

Stale sockets must be **deleted** after the edit (`rm ~/.ssh/cm-*`) or the
old master keeps serving the old route.

## The part worth remembering

**`fleet.py` already had this right.** It emits `%n` and carries a comment
dated 2026-09-09 describing this exact collapse — `ssh -G C01` and
`ssh -G C02` returning the same controlpath. The fix was applied to the
*generator* and never to the two static configs (`bin/helix.ssh.config`,
`bin/wsl-ssh-config`) or to helix's live `~/.ssh/config`, which is what a
human actually uses.

> A lesson learned in the generated path is not learned for the fleet until
> every file that shares the shape is checked.

That is the same sentence 9.25 wrote about `RestartCount` in
`helix-tunnel-task.ps1` vs `provision.ps1` — **the identical failure mode,
eight days apart, in a different file pair.** When you fix a class of bug,
grep the repo for the pattern rather than the file.

## Rule

Any ssh estate that tunnels multiple hosts through `127.0.0.1` on repeated
ports MUST key its mux socket on `%n`. `%h:%p` is only safe when the
hostname/port pair is globally unique — here it is unique per *tier*, not
per *box*.
