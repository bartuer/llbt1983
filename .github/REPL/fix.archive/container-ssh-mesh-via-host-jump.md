# The container mesh: every box reachable by alias, via `ProxyJump host`

MEASURED 2026-09-19. Plan 15 Phase 6.

## The result

```
from EVERY container:  ssh c05 cat /etc/hostname
c01 -> CPC-bazho-ZLP0Kctr      c02 -> CPC-bazho-ZLP0Kctr
c03 -> CPC-bazho-ZLP0Kctr      c04 -> CPC-bazho-ZLP0Kctr
c05 -> CPC-bazho-ZLP0Kctr
```

A two-hop chain resolved entirely by alias:

```
<any> container ──ProxyJump host──▶ peer distro     10.30.x:2200   (cNNwsl)
                 (its own distro,  ──▶ peer container 10.30.x:2222   (cNN)
                  172.17.0.1:2200)
```

:trap: **THERE IS NO SECOND HOP, AND AN EARLIER VERSION OF THIS FILE DREW
ONE.** It showed `container -> own distro -> peer distro :2200 -> peer
container :2222`, implying the peer's *distro* relays into its container.
It does not. `ProxyJump host` forwards to the final address directly, and
`ssh -vv` says so:

```
Executing proxy command: exec ssh -W '[10.30.2.154]:2222' host
Authenticated to 172.17.0.1 ([172.17.0.1]:2200)   <- the jump host
Authenticated to 10.30.2.154 (via proxy)          <- the TARGET, one hop
```

The jump host only needs a ROUTE to `10.30.x:2222`, not an ssh session on
the peer's distro. Drawing the extra hop makes the mesh look more fragile
than it is and sends a reader debugging a link that is never used.

Before this, `c02`'s container held exactly **one** block (`Host host`)
and no peer was nameable from inside any container.

## Why the distro's config cannot simply be copied in

Both reasons measured, and both defeat the obvious approach:

| | measurement |
|---|---|
| the 10.30 mesh is unreachable | `nc -z 10.30.2.154 2200` → **NO_ROUTE** (docker bridge is NAT'd off that subnet) |
| the relay blocks are the driver's | distro's `cNNwsl` ProxyCommands through `CNNwin`, unreachable from a container |

So `mNN*` blocks — the *fast* path on a distro — are dead weight in a
container, and the relay blocks point somewhere a container cannot go.
The working route is a hop through the container's own distro, which it
already reaches as `host`:

```
ssh -o ProxyJump=host root@10.30.2.154 -p 2200   ->   CPC-bazho-RP0DF
```

## `cNNwin` is deliberately NOT emitted

The user's stem list names it. It cannot work from a container:

```
nc -z 10.30.5.71 22          ->  CLOSED        (nothing on the mesh ip)
ssh c03win  from the distro  ->  CPC-bazho-8SBST   (relay, port 2303)
ssh c03win  from a container ->  timed out         (my first block)
```

The win tier is reachable only through the **driver's** relay tunnel. A
block dialling a closed port **hangs rather than refusing** — strictly
worse than an absent alias, which fails instantly and legibly. So the
container gets 2 stems × N + `host` = **11**, and `cNNwin` waits for a
route a container can actually use.

## Traps

:trap: **`cmd | docker exec -i CTR python3 - <<'EOF'` LOSES THE PIPE.**
The heredoc *replaces* stdin, so `sys.stdin.read()` returns the SCRIPT and
the piped payload never arrives. Measured `HOSTS=1` with **no error at
all**. Two stdin sources, one wins. Stage the payload as a file.

:trap: **DO NOT REUSE A VARIABLE ASSIGNED INSIDE A CONDITIONAL.** The
first wiring set `CM` in `container-up.sh`'s tmux-install branch and read
it at the end — so on a container that *already had* tmux, the variable
was unset and the mesh step silently no-opped. A value set on one path and
read on another makes a provisioning step **intermittent**, far harder to
diagnose than one that always fails.

:trap: **ORDER IS A CONSTRAINT.** The mesh step must run AFTER the stage
that writes `host`, because every peer block ProxyJumps through it. The
generator refuses (exit 2) rather than emitting aliases that cannot
resolve.

:trap: **A WORKING `ssh host` IS NOT A WORKING MESH.** The container
reaching its own distro makes the tier look provisioned while every peer
stays unnameable. It only surfaces when something tries to fan out FROM a
container.
