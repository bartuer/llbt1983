# The `sea` jump: client config, and the `-i` trap that makes it mandatory

Measured 2026-09-22 while executing plan 24 Phase 3 on c01
(`CPC-bazho-RP0DF`, 10.30.2.154).

## What this reaches

One reverse tunnel, published by the `sea-tunnel` systemd unit inside c01's
WSL distro:

```
sea:22200  ->  c01 distro 127.0.0.1:2200
```

Peers are reached by chaining one more hop over the 10.30 mesh (6-9 ms), not
by a second tunnel. There is exactly ONE tunnel in the estate — measured per
box: c01 `enabled/1 client`, c02-c05 `none/0`.

## The trap: `-i` does not apply to jump hosts

The obvious command line **does not work**:

```bash
ssh -J sea,root@127.0.0.1:22200 -i ~/.ssh/nx.rsa -p 2200 root@10.30.2.95 hostname
# root@127.0.0.1: Permission denied (publickey).
```

All five boxes failed identically. `-i` applies **only to the final target**;
a jump host takes its identity from `~/.ssh/config`. Since `127.0.0.1:22200`
had no `Host` block, the middle hop was offered no key at all.

The failure is misleading in the usual way: the error names `root@127.0.0.1`,
which looks like a problem on the jump box, when the cause is a client-side
config omission. The one-hop dial to the *same* address worked throughout.

**So the named block below is the mechanism, not documentation of one.**

## The config

Append to `~/.ssh/config` on any machine that should reach the fleet:

```sshconfig
Host seajump
     Hostname 127.0.0.1
     Port 22200
     User root
     IdentityFile ~/.ssh/nx.rsa
     ProxyJump sea
     StrictHostKeyChecking no
     UserKnownHostsFile /dev/null

Host s01
     Hostname 10.30.2.154
     Port 2200
     User root
     IdentityFile ~/.ssh/nx.rsa
     ProxyJump seajump
     StrictHostKeyChecking no
     UserKnownHostsFile /dev/null

# s02 10.30.2.95 · s03 10.30.5.71 · s04 10.30.5.25 · s05 10.30.5.74
# identical apart from Hostname.
```

And for helix (eastasia — its own tunnel, no peers behind it):

```sshconfig
Host shelix
     Hostname 127.0.0.1
     Port 23023
     User root
     IdentityFile ~/.ssh/nx.rsa
     ProxyJump sea
     StrictHostKeyChecking no
     UserKnownHostsFile /dev/null
```

It also needs the `sea` block itself:

```sshconfig
Host sea
     Hostname 43.106.59.17
     Port 21198
     User root
     IdentityFile ~/.ssh/nx.rsa
     StrictHostKeyChecking no
     ServerAliveInterval 15
```

## Four things a remote machine needs, not one

Copying only the `Host` blocks is the usual cause of "seajump works but s02
does not":

1. `~/.ssh/nx.rsa` — the one key for every hop (also authenticates to `sea`).
2. The **chain** of blocks: `sea` -> `seajump` -> `sNN`. A hop whose jump
   host is absent fails while the jump host itself still works; that
   asymmetry *is* the symptom.
3. The `sea-tunnel` unit UP on the jump box (`systemctl is-active sea-tunnel`).
4. `ControlPath=none` when *testing* — see below.

## Port scheme on `sea` — and why it is not the old one

| jump box | port on sea | reaches |
|---|---|---|
| c01 (southeastasia) | **22200** | c01's distro + the whole 10.30 mesh |
| helix (eastasia) | **23023** | helix's distro only (no peers in 10.18) |

`23023` mirrors helix's historical `sv:2323`, so the port still *names the
box* — the property the old `helix:2323 / c01:2301` scheme had.

**Do not reuse 2300-2399.** The Windows `fleet-tunnel` scheme still owns that
range on `sv` (helix 2323, C01 2301 … C05 2305) and those tunnels are
deliberately still running. Same number on a different host is a genuine
footgun when reading two `ss` outputs side by side.

`22200` predates the naming rule and is kept rather than churned: it is
proven, in use, and renumbering a working tunnel buys nothing but risk. New
jump boxes should follow the `23NNN` form.

## Two supervisors, because not every distro has systemd

| box | PID 1 | mechanism |
|---|---|---|
| c01 | `systemd` | `sea-tunnel.service` (`Restart=always`, `WantedBy=multi-user.target`) |
| helix | `init(Ubuntu)` | `/usr/local/sbin/sea-tunnel-supervise` + the `wsl.conf` `command=` boot hook |

`bin/sea-tunnel-install.sh` detects which and installs the right one — same
script, same contract (alive now, back at boot).

**Why helix has no systemd:** its `/etc/wsl.conf` *does* say `systemd=true`,
but the distro was started before that landed and needs `wsl --shutdown`.

**That shutdown is not available over ssh.** WSL distros are
per-Windows-user; ssh lands as `nx`, and R-WSLOWNER rule 1 says `nx` never
owns a distro. Measured: `wsl -l -v` as `nx` reports *"no installed
distributions"* while the distro is plainly alive. So `wsl --shutdown` over
ssh **silently succeeds and changes nothing** — rc=0, PID 1 unchanged. Grade
the state afterwards, never the exit code.

## Verify without logging in

```bash
ssh -O check sea                       # is a mux master hiding the truth?
ssh sea 'ss -ltn | grep 22200'         # is the forward actually published?
```

## Grading traps

**Grade DISTINCT hostnames, never five rc=0 rows.** A shared ControlPath has
already collapsed this fleet onto one box in an earlier session
(`controlpath-collapses-the-fleet.md`). Correct result:

```
s01 -> CPC-bazho-RP0DF
s02 -> CPC-bazho-PMBMN
s03 -> CPC-bazho-8SBST
s04 -> CPC-bazho-0U0P5
s05 -> CPC-bazho-ZLP0K
```

**Prove the route is genuine.** Five greens could also mean ssh quietly took
the direct mesh path. Stop the tunnel and re-dial:

```
systemctl stop sea-tunnel
ssh s02              -> Connection closed          <- route really is via sea
ssh -p 2200 root@10.30.2.95  -> CPC-bazho-PMBMN    <- CONTROL: box is up
systemctl start sea-tunnel
ssh s02              -> CPC-bazho-PMBMN
```

Without that control, "s02 failed" is ambiguous between *the tunnel carries
it* and *the box died*.

## Latency

| path | measured 2026-09-22 |
|---|---|
| c01 -> `sea` TCP+banner | min 5.4 / median 8.4 / max 14.8 ms |
| c01 -> `sv` (old relay) | median 174.9 ms |
| jump box -> any peer on :2200 | 6-9 ms |

`sea` is 11-25x closer than `sv`, which is why the second hop costs ~1% of
the cross-region leg and a per-box tunnel would buy nothing.

**ICMP is blocked to both relays** — `ping` reports 100% loss against hosts
that are 8 ms away on TCP. Always measure the port you actually use.

---

## cj00 — japan east, 2026-09-23

The first box reached this way that is **not on the 10.30 mesh at all**, and
that is the point: the mesh does not span regions, so for a japan east box
the sea tunnel is not a convenience over a direct route, it is the **only**
route.

```
sea:22202  ->  cj00 distro 127.0.0.1:2200
cj00 = CPC-bazho-P6KXE, 10.12.0.153/17, Ubuntu 26.04
```

Client block (this driver's `~/.ssh/config`):

```sshconfig
Host cj00
     Hostname 127.0.0.1
     Port 22202
     User root
     IdentityFile ~/.ssh/nx.rsa
     IdentitiesOnly yes
     ProxyJump sea
     StrictHostKeyChecking no
     UserKnownHostsFile /dev/null
```

Verified: bare `ssh cj00` answers `CPC-bazho-P6KXE`; a `fleet-ssh.sh -t ''
-b cj00` sweep renders; the five 10.30 boxes are unaffected.

### `IdentitiesOnly yes` is new here, and it is not cosmetic

This driver's `Host *` block sets `StrictHostKeyChecking`/`BatchMode` but
pins **no identity**, so ssh offers `id_rsa`, `id_ecdsa`, `id_ed25519`…
before `nx.rsa`. On a box carrying several keys that can exhaust
`MaxAuthTries` before the right key is tried — failing as `publickey` while
the correct key sits unoffered. MEASURED before the block existed:

```
ssh -G cj00  ->  port 22   identityfile ~/.ssh/id_rsa (…and 4 more)
```

Port 22, default keys, no proxy: every field wrong, and the resulting error
names `root@127.0.0.1`, which is not where the fault is.

### :trap: THIS FILE IS THE DURABLE COPY; `~/.ssh/config` IS NOT

`~/.ssh/config` is shared mutable state that `fleet.py sshconfig`
REGENERATES (see `ssh-config-is-shared-mutable-state.md`), and that
generator emits `mNNwsl` stems and **no `sea`/`cj00` blocks at all**. A
regen therefore silently deletes this route, and the failure looks like the
tunnel died. Re-append from here; do not re-derive from memory.

### The region is why the mesh-IP fix landed the same day

cj00 answers `10.12.0.153/17`. The fleet's old detector matched the literal
`10.30.`, so on this exact box it returned **empty** — measured through this
tunnel:

```
MESH_IP=10.12.0.153        <- 10.x AND /17 rule
OLD_10.30_CHECK=[]         <- the shipped check, on a healthy box
```

An empty answer there is not cosmetic: `box-bootstrap.sh` prints
`NONE-10.30` and then tells the operator to `wsl --shutdown` a correctly
configured box.


---

## helix's `host` alias — `fleet.py`'s token path, and how it was dead

**2026-09-24.** helix is the only box in the estate with a logged-in
`az`, so it is the only one that can mint `fleet.py`'s ARM token. That
token is minted by running `az` **over the `host` ssh alias**
(`fetch_token()` -> `host_sh()`), and on helix that alias was:

```sshconfig
Host helixwsl host
     Hostname 127.0.0.1
     Port 2200
     ProxyJump helixwin          # helixwin = 127.0.0.1:2323
```

`helixwin` is the relay tunnel **plan 23 removed**. A dead `ProxyJump`
does not fail fast — `ssh host` hung to a banner timeout, so `fleet.py
live` exited silently (rc=1, no output) and `ls` printed the reassuring
`power unavailable (dataplane) — showing inventory only`.

Correct form (user ruling: *"use 23023, helixwsl currently tunnel via
sea 23023"*) — helix reaches its own distro through the forward it
publishes on the jump box:

```sshconfig
Host helixwsl host
     Hostname 127.0.0.1
     Port 23023
     User root
     IdentityFile ~/.ssh/nx.rsa
     IdentitiesOnly yes
     StrictHostKeyChecking no
     UserKnownHostsFile /dev/null
     ProxyJump sea
```

Verified:

```
ssh host                -> CPC-bazho-DOABL
fleet.py token --force  -> token cached at /tmp/.fleet-armtok
fleet.py live           -> 31 boxes, all Running
```

:trap: **TWO BLOCKS CAN CLAIM `host`, AND THE FIRST ONE WINS.** helix's
config had `Host helixwsl host` at line 49 and a later `Host host` at
1497. `ssh -G host` resolved to the *earlier* one, so editing the
obvious block changed nothing. Check with `ssh -G`, not by reading.

:trap: helix's checkout is `/workspace/research/cluster`, not
`/workspace/cluster` — running `fleet.py` from the wrong path is a
separate way to get "nothing happened".
