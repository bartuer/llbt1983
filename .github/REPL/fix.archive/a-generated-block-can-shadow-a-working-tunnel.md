# A generated Host block can SHADOW a working tunnel — and win silently

MEASURED 2026-09-25 on c00 (10.30.1.102, southeastasia), while adding
the FQDN alias to `bin/ssh-config-render.sh` for plan 25 item 9.2.

## The symptom the user hit

```
$ ssh cj00d
ssh: Could not resolve hostname cpc-bazho-p6kxe.internal.cloudapp.net:
     Name or service not known
```

That one is a PRE-EXISTING bug and a different shape: the hand-curated
`cj00d` block sets `Hostname` to a NAME, so ssh must resolve it — and
`internal.cloudapp.net` is VNet-scoped, NXDOMAIN from another region.
It is correct only from a japaneast peer.

## The bug it exposed, which was MINE and worse

The renderer emits one block per box in `fleet-ips.json`. That registry
carries ALL 31 boxes across three regions, so from c00 it emitted:

```
Host cj00wsl mj00wsl cj00 mj00 cpc-bazho-p6kxe.internal.cloudapp.net
     Hostname 10.12.0.153
     Port 2200
```

`10.12.0.153` is cj00's REAL address. It is also **unroutable from
c00** — the two regions are joined by the `sea` tunnel and nothing
else:

```
c00  $ ssh -p 2200 root@10.12.0.153     -> Connection timed out
c00  $ ssh cj00                          -> CPC-bazho-P6KXE   (tunnel)
```

So there were TWO `Host cj00` blocks: a hand-curated one that WORKS
(`Hostname 127.0.0.1  Port 22202  ProxyJump sea`) and a generated one
that CANNOT connect.

## Why it did not show up as a failure

**ssh takes the FIRST matching block.** The hand-curated region sits
above the generated marked region, so the tunnel kept winning and
`ssh cj00` kept returning `CPC-bazho-P6KXE`. Every test passed.

:trap: **THE DAMAGE IS LATENT, NOT PRESENT.** The dead block becomes
live the moment anything reorders the file — a new hand-curated entry
above the marker, a renderer that moves its region, a manual edit. At
that point japaneast goes dark with NO edit to blame and no gate red,
because every fleet gate appends `wsl`/`u` to a SOUTHEASTASIA name and
never dials a cj box at all.

## The fix: the renderer owns only what this host can route to

Skip by **REGION**, not by name, so the rule holds as boxes are added:

```python
if REGION_OF.get(key) and MY_REGION and REGION_OF[key] != MY_REGION:
    print(f"# {key}: {REGION_OF[key]} -- reached over a TUNNEL ...")
    continue
```

`MY_REGION` is DERIVED — this host's own `ip -4 -o addr` matched
against the registry — never hardcoded, because the same script runs on
every box and a baked-in answer is wrong everywhere but one. It falls
back to `None` (emit everything, old behaviour) for an unknown host, so
a new driver never silently loses blocks.

A skipped box prints a COMMENT saying which region it is in and why.
Silently omitting it is how "8 boxes were never created" happened: an
absent row reads as complete.

## It had already shipped to 7 peers

The broken renderer was deployed before the bug was found, so every
peer carried **48 dead `Host cj*` blocks**:

```
BOX  cj_blocks  cj00 resolves to   real dial
c01  48         10.12.0.153        Connection timed out
c03  48         10.12.0.153        Connection timed out
```

After re-deploying the fixed renderer: `cj_blocks` **0 on 7/7**, FQDN
aliases retained (18), peer resolution unchanged
(`c03wsl -> 10.30.5.71`), and the FQDN mesh dial still lands 7/7.

## The general rule

**A config generator must emit only what the GENERATING HOST can
reach.** A registry that spans regions is a fact about the ESTATE; a
Host block is a claim about THIS box's routing. Conflating them
produces blocks that are correct as data and dead as configuration —
and when they collide with a working hand-curated route, the collision
is resolved by file ORDER, which nothing tests.

Related: `deploying-to-the-driver-eats-the-config-you-dial-through.md`,
`mesh-keys-regen-drops-the-jump-blocks.md`.
