# The ssh config, hop by hop — and why `127.0.0.1` is never your machine

Written 2026-09-11 from the live `~/.ssh/config`, because the generated
config is correct but *unreadable without this key*, and the same two
misreadings keep recurring: the bare alias, and the loopback address.

## The chain, bottom-up

Read a `Host` block from the **last** hop backwards. For C01:

```
you
 └─ sv            47.77.236.244          the public relay, key ~/.ssh/relay2
     └─ 127.0.0.1:2301                   C01's reverse tunnel, landing ON sv
         └─ C01win      Windows, user nx
             └─ -W 127.0.0.1:2222        forward INTO the box
                 └─ C01wsl   Ubuntu distro, root
                     └─ ProxyJump → 127.0.0.1:2224
                         └─ C01       the CONTAINER
```

**`Hostname 127.0.0.1` is loopback on the PREVIOUS hop, not on your
machine.** Port 2301 means "localhost *as sv sees it*", which is where
C01's outbound tunnel terminates. This is the single most confusing line
in the file, and it is what makes the whole design work: nothing ever
dials a box. Every box dials *out* to sv, and we ride that tunnel back.

Consequence worth internalising: **if a box's tunnel is down, no config
change can reach it.** There is no address to fix — the port on sv simply
has nothing behind it.

## Six aliases per box = three layers × two identities

| alias    | lands in            | port | user     |
|----------|---------------------|------|----------|
| `C01win` | Windows             | 2301 | `nx`     |
| `C01wsl` | fleet distro        | 2222 | root     |
| `C01u`   | fleet distro        | 2222 | `bazhou` |
| `C01e`   | **human** distro    | 2223 | root     |
| `C01eu`  | **human** distro    | 2223 | `bazhou` |
| `C01`    | **the CONTAINER**   | 2224 | root     |

Two identities because of R-IDENTITY: `nx` is the local fleet account,
`bazhou` is the Entra human. They are disjoint namespaces, not aliases of
one another.

Two distros because the fleet distro is created unattended, while the
human distro needs an interactive logon (the S4U wall) — so they cannot be
the same thing and are deliberately on different ports.

## :trap: THE BARE NAME IS THE CONTAINER

`C01` does **not** mean "the box". Item 10.1 moved the bare alias onto the
container tier, and it has since caused four separate failures — a healthy
box reported RED, an IP cached under the wrong key, an empty IP cache, and
a `powershell.exe: command not found` from asking a Linux container for a
Windows binary.

Before sending a command, ask **which OS must execute this?**

```
Windows things (az, powershell, registry, Excel)   -> C01win
distro things  (tmux services, docker CLI, L-server) -> C01wsl
container tier only                                  -> C01
```

Settle it in one command when unsure:

```bash
ssh C01 'grep ^PRETTY /etc/os-release; ls /.dockerenv 2>/dev/null && echo CONTAINER'
```

Measured: `C01`/`C02` report **Azure Linux 3.0 with `/.dockerenv`**;
`C01wsl`/`C02wsl` report **Ubuntu 26.04** without it.

## Why ports 2301/2302/2323 are not derivable

`RELAY_PORTS = {"C01": 2301, "C02": 2302, "helix": 2323}` are **deployed
facts**, not an index calculation. They were assigned as boxes came up, and
helix's 2323 breaks any "2300 + N" rule. A new box takes the next free port
(`_next_free_relay_port`), which is why the allocation must be read, never
recomputed.

## What this means for a NEW box

The chain above is the *end state*. A bare box has none of it:

1. **REST** installs Windows sshd + `nx` + our key (stage 1a — works
   unattended, no tunnel needed).
2. The box generates a keypair and dials sv. **sv must have that public
   key**, or the tunnel exits immediately (`TUNNEL_EXITED_EARLY=True`) —
   this is the one human act.
3. Only then does `127.0.0.1:<port>` on sv mean anything, so `C0Nwin`
   becomes reachable.
4. The distro (2222) is installed **over ssh** — `wsl --install` refuses
   LOCAL SYSTEM, so REST can never do it.
5. `fleet sshconfig` emits the six blocks.

**Port 22 is NOT the peer path.** Measured with a control: C01's port 22 is
closed to a same-subnet peer exactly like an unprovisioned box's, while
C01:2222 is open. So box-to-box reach runs through the *distro*, not
Windows — and that only exists after step 4.
