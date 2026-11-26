# The 10.x mesh DOES span some regions — 10.18 ↔ 10.12 is direct

> :***_SUPERSEDED_IN_PART,_2026-09-25. ***  This document concludes the
> 10.30 block is **policy-filtered**.  That inference is REFUTED by a
> two-observer measurement: helix and cj00 (different regions) reach the
> SAME five 10.30 boxes and miss the SAME five, and cj11 <-> c11 carries a
> real cross-region ssh login in both directions at 16 MB/s.  The dark
> boxes were simply NOT RUNNING.  The measurements below stand; the
> filtering conclusion does not.  See
> [`cross-region-mesh-is-open.md`](cross-region-mesh-is-open.md).

MEASURED 2026-09-23, while provisioning cj00. This **corrects a claim made
earlier the same day** in `sea-jump-client-config.md` and in the cj00 commit
message: "the 10.30 mesh does not span regions, so for a japan east box the
sea tunnel is the ONLY route." That is true **of this driver**, and it was
over-generalised into a property of the fabric. It is not one.

## The reachability matrix

Every cell is a bounded TCP dial to `:2200`, read as an SSH banner. `-` is
the diagonal.

| from ↓ to → | 10.30 (driver, southeastasia) | 10.18 (helix, eastasia) | 10.12 (cj00, japaneast) |
|---|---|---|---|
| **10.30** driver | – | **blocked** | **blocked** |
| **10.18** helix  | **blocked** | – | **OPEN** |
| **10.12** cj00   | **blocked** | **OPEN** | – |

`10.18 ↔ 10.12` is **bidirectional and symmetric** — verified as a real ssh
session, not merely an open port:

```
cj00  -> ssh 10.18.2.161 -p 2200  ->  CPC-bazho-DOABL   CJ00_TO_HELIX_OK
helix -> dial 10.12.0.153:2200    ->  SSH-2.0-OpenSSH_10.2
```

Throughput is symmetric too, 50 MB over ssh each way:

| leg | rate |
|---|---|
| helix → cj00 | 16 MB/s |
| cj00 → helix | 16 MB/s |

## It is a FIREWALL/NSG boundary, not routing

The tempting explanation — "different regions, no route" — is disproved by
the routing table. cj00 has an identical route to both blocks, via the same
gateway:

```
ip route get 10.18.2.161   ->  via 10.12.0.1 dev eth0   (WORKS)
ip route get 10.30.1.102   ->  via 10.12.0.1 dev eth0   (BLOCKED)
```

Same next hop, same interface, opposite outcomes. And the block is
**wholesale, not per-port** — measured from cj00 to the 10.30 box:

```
10.30.1.102:22    blocked
10.30.1.102:2200  blocked
10.30.1.102:3389  blocked
```

A host firewall scoped to the wrong subnet would refuse the mesh ports and
leave others alone. Everything being dark, with a route present, is the
signature of a **network-level** boundary (NSG/peering) — so it is not
fixable from inside a box, and `box-bootstrap.sh` widening its allow-list
cannot open it. The allow-list fix from earlier today is still required
(a box must admit its peers) but it is **not sufficient** across this edge.

Corroborating: the 10.30 boxes carry **no** `fleet-mesh-*` host rules and
`DefaultInboundAction=NotConfigured` on the Hyper-V profile, yet 10.30↔10.30
works — so the intra-block path is not being granted by those rules either.

## Is it the REGION PAIR, or something special about these two BOXES?

Asked deliberately, because "10.18 talks to 10.12" would be a much weaker
finding if it were a one-off host ACL rather than a fabric property.
Checked, and **nothing about either box is special**:

* helix is an ordinary mirrored WSL distro -- `networkingMode=mirrored`,
  one `eth0` on its /17, the same shared `172.25.159.143/32` lserver alias
  every fleet box carries. Identical shape to the 10.30 boxes.
* No extra interface, no tunnel device, no static route: helix's table is
  just `default via 10.18.0.1` plus the on-link /17.

**But the evidence does NOT yet prove the whole blocks are peered**, and
that distinction matters. Each side can reach exactly ONE address in the
other block -- the other box:

```
helix -> 10.12.0.153:2200  OPEN        cj00 -> 10.18.2.161:2200  OPEN
helix -> 10.12.0.1         dark        cj00 -> 10.18.0.1         dark
helix -> 10.12.0.154       dark        cj00 -> 10.18.2.162       dark
```

Those `dark` rows are **ambiguous and must not be read as blocked**: we
have no evidence anything is listening at `.154`/`.162`, and a gateway
that ignores :2200 is normal. The honest statement is:

> **the one live host on each side reaches the one live host on the
> other.** Whether the full /17s are peered is UNTESTED -- it needs a
> second live box in either block, which the fleet does not have yet.

The 10.30 boundary is firmer, because there the control exists. Same two
addresses, same minute, two vantage points:

```
                        from cj00 (10.12)      from the driver (10.30)
10.30.2.154:2200        BLOCKED/timeout        OPEN
10.30.5.71:2200         BLOCKED/timeout        OPEN
```

Both targets are demonstrably alive and listening. From cj00 they do not
REFUSE -- they time out. A silent drop against a known-good listener is a
filtered path, not an absent host, and the paired control is what makes
that conclusion safe rather than inferred from a dark address.

## :trap: "SAME REGION" IS A BILLING LABEL, NOT A LATENCY MEASUREMENT

`eastasia` and `japaneast` are distinct ARM regions that peer, and the
reflex is to expect a LAN-like hop. MEASURED TCP connect, 5 dials each:

| pair | same ARM region? | latency |
|---|---|---|
| helix (10.18) ↔ cj00 (10.12) | **no** — eastasia vs japaneast | **53–55 ms** |
| driver (10.30) ↔ its own peer (10.30) | **yes** — both southeastasia | **111–113 ms** |

**The cross-region pair is 2x FASTER than the same-region pair.** So neither
"same region ⇒ fast" nor "cross region ⇒ slow" survives measurement here.
Do not reason about this topology from region names; dial it.

(The 113 ms intra-10.30 figure is itself worth a second look — it is high
for a shared /17 and may indicate the driver's own path is hairpinning.
Recorded, not yet chased.)

## What this changes

**The sea tunnel is still required, and for an unchanged reason.** THIS
DRIVER reaches neither 10.18 nor 10.12, so `ssh cj00` and `ssh helix` must
go via `sea`. Nothing about the driver's access improved.

**What is new is a peer path inside the eastasia/japaneast pair.** That is
the practically useful part, and it is exactly where the artifact-transport
rule already pointed (`ado-lfs-artifact-transport.md`):

> use ADO LFS to get bytes INTO a region, use the peer link to move them
> AROUND one.

16 MB/s helix↔cj00 versus 4.35 MB/s from ADO means a multi-box japan east
rollout should pay the ADO leg **once** and fan out over the peer link —
~3.7x on every box after the first.

**Provisioning cj00 FROM helix is therefore reasonable**, with one caveat
already measured: helix holds no `archive/*.tar.gz`, so its first act would
be the same ADO pull. That is fine when the artifact is then reused for
several boxes; it is pure overhead for one box.

## The `sea` setup, so helix can drive the provisioning

Two different paths, and they are for two different jobs. Keeping them
straight is the whole operational point of this note.

```
        THIS DRIVER (10.30)                 helix (10.18)  <--16 MB/s-->  cj00 (10.12)
                |                                  |                          |
                +--- ssh -J sea -----> sea <-------+--------------------------+
                      (control plane)      (each box's own reverse tunnel)
```

* **`sea` is the CONTROL path.** It is how a box with no IP route to
  another is reached at all -- and it is the only way THIS driver touches
  helix or cj00. It is a jump host, not a data path: bytes crossing it pay
  a relay hop.
* **The 10.18 <-> 10.12 link is the DATA path.** 16 MB/s, direct, no relay.

### What each box publishes

Every box runs its own `sea-tunnel` unit exposing its distro sshd
(`127.0.0.1:2200`) on a port of the `sea` jump box. Currently live
(`ss -lnt` on sea, 2026-09-23):

| port | box | region |
|---|---|---|
| 22201 | c00 / `CPC-bazho-OUQ6D` | southeastasia (10.30) |
| 22202 | cj00 / `CPC-bazho-P6KXE` | japaneast (10.12) |
| 23023 | helix / `CPC-bazho-DOABL` | eastasia (10.18) |

Install one on a new box with `bin/sea-tunnel-install.sh --port <NNNNN>`
(see `sea-jump-client-config.md`); the port persists to
`/etc/default/sea-tunnel`.

### Client config helix needs to drive cj00

helix does **not** need the tunnel to reach cj00 -- it has the direct IP
route, which is the faster path and the one to use for data. Put this in
helix's `/root/.ssh/config`:

```sshconfig
# cj00 over the DIRECT japaneast link -- 16 MB/s, no relay.
Host cj00
     Hostname 10.12.0.153
     Port 2200
     User root
     IdentityFile ~/.ssh/nx.rsa
     IdentitiesOnly yes
     StrictHostKeyChecking no
     UserKnownHostsFile /dev/null
```

:trap: `IdentitiesOnly yes` is load-bearing -- without an identity pinned,
ssh offers `id_rsa`/`id_ecdsa`/`id_ed25519` first and can exhaust
`MaxAuthTries` before `nx.rsa`, failing as `publickey` with the right key
never sent.

And the `sea` block itself, for reaching anything that is NOT in the
eastasia/japaneast pair:

```sshconfig
Host sea
     Hostname 43.106.59.17
     Port 21198
     User root
     IdentityFile ~/.ssh/nx.rsa
     IdentitiesOnly yes
     StrictHostKeyChecking no
     ServerAliveInterval 15
```

### Why driving from helix is easier -- and the one caveat

Because helix and cj00 are in the same routable pair, helix can treat cj00
as an ordinary mesh peer: `ssh cj00`, `rsync`, `scp`, `fleet-ssh.sh -b
cj00` all work with no jump, no `ProxyJump`, no relay in the byte path.
From THIS driver every one of those pays the `sea` hop.

The caveat is already measured (`ado-lfs-artifact-transport.md`): helix
holds **no** `archive/*.tar.gz`, so a provision driven from helix begins
with the same ~4.35 MB/s ADO pull. That is the right trade for a
MULTI-box rollout -- pay ADO once, fan out at 16 MB/s -- and pure overhead
for a single box.

## How to re-test this cheaply

Reachability is an NSG property and can change without notice. One bounded
command, no assumptions:

```bash
for t in 10.18.2.161:2200 10.12.0.153:2200 10.30.1.102:2200; do
  printf '%-22s ' "$t"
  timeout 6 bash -c "exec 3<>/dev/tcp/${t%:*}/${t#*:}" 2>/dev/null \
    && echo OPEN || echo blocked
done
```

:trap: **BOUND EVERY DIAL.** A blocked address here does not refuse — it
HANGS. The driver's dial to 10.12 returned rc=124 at the timeout, and an
unbounded probe would have hung the session (see `survive_lost_host.md`,
where exactly that cost 357 delivery failures).

---

## c17 (10.30.3.63) — reachable all along, and ARM does not know it exists

MEASURED 2026-09-23, immediately after a `/fleet_ssh c06 - c17 all ssh
access` sweep reported all twelve `(unreachable)`.

That sweep was **right about c06–c16 and wrong about c17**, for a reason
worth recording: the wrapper can only dial what `~/.ssh/config` defines,
so "no `Host` block" and "no box" render identically as `(unreachable)`.
c17 had no block, so it read as dead. It was not:

```
10.30.3.63:2200   SSH-2.0-OpenSSH_10.2p1 Ubuntu-2ubuntu3.6
ssh m17wsl        CPC-bazho-859WW   10.30.3.63/17
```

It is in **this driver's own /17** (`southeastasia`, 10.30), so it needs no
sea jump and no relay — a direct mesh dial, exactly like m00–m05.

:trap: **`(unreachable)` IS A STATEMENT ABOUT THE DIAL, NOT ABOUT THE BOX.**
It means "this sweep got no answer", and a missing alias produces it just as
faithfully as a dead machine. Twelve of them in a column reads like a dead
fleet, which is the uniformity trap `SKILL.md` already warns about — the
control that separates the two cases is dialling the **IP** directly, which
needs no config at all.

:trap: **ARM INVENTORY IS NOT THE FLEET.** `fleet.py ls` lists 31 boxes,
C01–C16 + CI01–CI14 + helix, and **c17 is in none of them** — yet it
answers ssh and holds a mesh address. So the inventory is a *lower bound*
on what exists. `fleet ls` now says so rather than hiding it:

```
31 boxes | 0 Running | 5 IPs known (2 cached for boxes not in this inventory)
```

The two are c00 (also absent from inventory, also live) and c17.

### What was added

`bin/fleet-ips.json` gains `"c17": "10.30.3.63"`, so `meshconfig`
renders it for every box:

```sshconfig
Host c17
     Hostname 10.30.3.63
     Port 2200
```

and a hand-maintained client block, because `fleet.py sshconfig`
generates from the SCHEME and cannot learn a box ARM does not list:

```sshconfig
Host m17wsl M17wsl c17 c17wsl
    HostName 10.30.3.63
    Port 2200
    User root
    IdentityFile ~/.ssh/nx.rsa
    IdentitiesOnly yes
```

### c06–c16 really are unreachable

Not an alias gap — there is nothing to dial. No `Host` block under any
spelling (`cNN`, `cNNwsl`, `mNNwsl`, `cNNwin`), no cached IP, and a scan of
`10.30.3.60–.66` found **only .63 open**. They are provisioned-in-ARM but
not yet on the mesh.

### Scanning the /17 found TWO MORE boxes nobody had listed

Prompted by "at least C14 - C17 2200 listen". ARM lists C14/C15/C16 but
carries **no IP** for any of them, so there was nothing to dial. Scanning
`10.30.{1,2,3,5}.1-254:2200` (1016 addresses, `-j128`, 3 s bounded probe,
~60 s wall) is what found them:

```
10.30.1.102  CPC-bazho-OUQ6D   known (c00)
10.30.2.95   CPC-bazho-PMBMN   known (c02)
10.30.2.154  CPC-bazho-RP0DF   known (c01)
10.30.3.63   CPC-bazho-859WW   c17 -- user-supplied
10.30.5.25   CPC-bazho-0U0P5   known (c04)
10.30.5.71   CPC-bazho-8SBST   known (c03)
10.30.5.72   CPC-bazho-03PFZ   *** NEW ***
10.30.5.74   CPC-bazho-ZLP0K   known (c05)
10.30.5.75   CPC-bazho-U41JR   *** NEW ***
```

Both new boxes accept `nx.rsa`, run Ubuntu 26.04, and carry a clean
`/workspace/cluster` at `10eaac7` with **0 unpushed commits** — checked
before touching them, because a box's own checkout is where this fleet
keeps work that exists nowhere else.

**Reachable boxes went 6 -> 9.**

:trap: **THE HOSTNAME DOES NOT ENCODE THE BOX NUMBER.** `CPC-bazho-03PFZ`
says nothing about whether it is C14, C15 or C16, the Windows
`%COMPUTERNAME%` is the same opaque string, and nothing in the repo maps
them. So these are keyed by **address** (`m5-72`, `m5-75`) rather than by a
guessed `mNN`. A wrong number is worse than no number: every later sweep,
recipe and mesh entry would inherit it silently. Rename once a mapping is
authoritative -- `fleet.py ls` gaining an IP for C14-C16 would settle it.

:trap: **`-t ''` IS NOT "the default tier".** Registering the new boxes
under a bare `Host m5-72` and sweeping with `-t ''` rendered the SEVEN
known boxes `(unreachable)` while the two new ones answered -- the empty
tier strips the `wsl` suffix every existing alias needs. The inverted
result (old boxes dead, new boxes alive) is the tell. Aliases now cover
both spellings.

---

## C09-C16 are in southeastasia and NOT on 10.30/17 — measured 2026-09-24

Asked for "all target provision box ip and name" (C06-C17). Four of the
twelve are provisioned and addressed; **eight have no address on this
driver's subnet at all**, and that is a fact about the FABRIC, not a
gap in the scan.

| box | ip | pool | mem |
|---|---|---|---|
| C06 | 10.30.5.73 | SPO_southeastasia | 128GB |
| C07 | 10.30.5.72 | SPO_southeastasia | 128GB |
| C08 | 10.30.5.75 | SPO_southeastasia | 128GB |
| C17 | 10.30.3.63 | SPO_southeastasia | 128GB |
| C09-C13 | — | AugLoopWorkFlowsSouthEastAsia | 64GB |
| C14-C16 | — | 1ESSydney_SouthEastAsia | 64GB |

All twelve report `powerState=Running` and `location=southeastasia`.

### The discriminator is the POOL, not the region

Every box that this driver can reach is in **`SPO_southeastasia`**. The
eight it cannot reach are in two *other* pools in the *same* region.
Same `location`, different subnet — so "southeastasia" is not a
reachability predicate, and a plan that treats region as a proxy for
route will be wrong about two thirds of its targets.

### :trap: A NEGATIVE SCAN NEEDS A CONTROL, AND ONE OF MINE FAILED

Looking for the missing eight, I scanned the /17 for RDP on `:3389` on
the theory that an unprovisioned box answers RDP but not sshd. It
returned one transient host. **That result was worthless**, and the
control says why:

```
10.30.1.102:3389  dark      <- c00, THE BOX I AM ON
10.30.5.75:3389   dark      <- c08, known up
```

`:3389` is blocked fleet-wide, so the scanner could not have reported
a hit even from a box sitting in front of it. A scan whose control
cannot produce a positive proves nothing about its negatives.

The `:2200` scan **does** pass that control (both boxes answer), and it
found exactly ten hosts across the full `10.30.0.0–10.30.127.255`
range — the six original, plus C06/C07/C08 and C17. So the eight are
genuinely absent from this /17 rather than merely missed.

### :trap: A STALE `Host` BLOCK LOOKS LIKE A ROUTE

helix's `~/.ssh/config` carries `Host c09wsl … c16wsl` blocks, which
reads as "helix knows how to reach them". It does not:

```
ssh -G c09wsl  ->  hostname c09wsl   port 22
```

`ssh -G` echoes the literal alias when no `HostName` is set, so the
block resolves to *its own name*. These are scheme placeholders emitted
by `fleet.py sshconfig` for boxes the numbering predicts, not addresses
anyone measured. Grep finding a `Host` line is not evidence of a route;
`ssh -G` returning something *different from the alias* is.

### What would actually close it

The user notes they can ssh **from C09-C16 into c00**. That direction
is the lead worth pulling: a box that dials in reveals its source
address in c00's `sshd` log. Today that log shows only the ten known
10.30 hosts, so the inbound connection has not happened yet — but one
login from each of the eight would name all eight addresses with no
scanning and no permissions at all.
