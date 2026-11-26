# The ISLAND is the route. The REGION predicts nothing.

MEASURED 2026-09-25 on **c16** (`CPC-bazho-3UU99`, japaneast 10.12.0.127,
island `sydney`), dialling `:2200` from the box itself. One table settles
it, and it carries its own controls:

```
box   ip              region          island   verdict  ms
c14   10.30.10.50     southeastasia   sydney   OPEN       69   <- cross-REGION
c15   10.30.10.52     southeastasia   sydney   OPEN       70   <- cross-REGION
cj00  10.12.0.153     japaneast       main     TIMEOUT  8008   <- SAME region
cj10  10.12.0.249     japaneast       main     TIMEOUT  8007   <- SAME region
c09   10.30.5.155     southeastasia   main     TIMEOUT  8007   <- CONTROL
helix 10.18.2.161     eastasia        main     TIMEOUT  8008   <- CONTROL
```

Read the two columns against the verdict:

- **region**: same-region boxes are DARK (2/2), cross-region boxes are
  OPEN (2/2). The predicate is not merely weak, it is *anti*-correlated.
- **island**: every `sydney` row is OPEN, every `main` row is TIMEOUT.
  6/6, no exceptions.

The `c09` and `helix` rows are the positive controls that keep this from
being a two-point coincidence: they are off-island in a *third* and
*fourth* combination of region/address block, and they behave exactly as
island predicts.

## What it broke

`bin/ssh-config-render.sh` decided whether to emit a direct `Host` block
with this test:

```python
if REGION_OF.get(key) and MY_REGION and REGION_OF[key] != MY_REGION:
    continue        # "reached over a TUNNEL from this region"
```

The *reasoning* around it was sound and is still in the file — a direct
block that cannot connect will shadow a working tunnel alias, because ssh
takes the first matching block. Only the **predicate** was wrong.

On c16 the consequence was precise and silent: c16 emitted **no block for
c14 and c15 — the only two boxes it can actually reach** — while emitting
nothing for the twelve `cj*` boxes it cannot, which happened to be right
for the wrong reason. A renderer that is correct on 12 rows and wrong on
the 2 that matter still reads as a working renderer.

Worse, the two renderers *disagreed about the same island*:
`bin/ssh-config-islands.sh` already emitted `ProxyJump c16` for c14/c15,
i.e. it knew the sydney island is reached through c16 — while
`ssh-config-render.sh`, running ON c16, denied that c16 could reach them.

## The fix

Read `islands` from the registry (`bin/fleet-ips.json`, schema 4) and
skip by ISLAND:

```python
_peer_island = ISLAND_OF.get(key, "main")
if MY_ISLAND and _peer_island != MY_ISLAND:
    continue
```

`MY_ISLAND` is derived the same way `MY_REGION` already was — match this
host's own addresses against the registry, never hardcode. The same
script runs on every box; a baked-in answer is wrong everywhere but one.

## Why region LOOKED right for so long

Because for 28 of 31 boxes it is *accidentally* right. Region and island
coincide everywhere except the sydney island, which is the one island
that spans two regions (c16 in japaneast, c14/c15 in southeastasia). The
predicate was written when the fleet was one region and inherited an
assumption that stopped being true the day c16 was recreated in
japaneast — the same shape as plan 32's firewall bug, where
`-RemoteAddress 10.30.0.0/16` was *true* until a second region existed
and then became a latent bug that failed nothing loudly.

:trap: **REACHABILITY IS NOT DERIVABLE FROM THE ADDRESS, AND NOT FROM THE
REGION EITHER.** `10.30.x` spans TWO islands: c00 (10.30.1.102, odsp) and
c09 (10.30.5.155, main) share a /17 and are mutually EHOSTUNREACH.
`ssh-config-islands.sh` already recorded the address half of this trap;
this is the region half, and it cost a renderer that was wrong on exactly
the boxes it was being run to reach.

## Regression control

The predicate change was diffed per observer BEFORE applying — old
(region) vs new (island) emitted-box sets:

```
observer island   old_n  new_n  delta
helix    main     0      17     +cj00..cj11, c09..c13
c00      odsp     17     10     -c09..c13, c14, c15
cj00     main     13     17     +c09..c13  -c16
c09      main     17     17     +cj00..cj11  -c00..c08, c14, c15, c17
c16      sydney   13     3      +c14, c15  -cj00..cj11
c01      odsp     17     10     -c09..c13, c14, c15
```

Every delta is the old predicate's bug footprint, and each is independently
confirmed by a measurement already in the archive: c00↔c09 mutual
EHOSTUNREACH despite the shared /17 (so the old rule emitting c09 from c00
was wrong), and c16→c14/c15 OPEN at 70ms (so omitting them was wrong).

## Verification

After `bin/ssh-config-render.sh --apply` on c16:

```
c14    10.30.10.50:2200 user=root   proxy=none
c15    10.30.10.52:2200 user=root   proxy=none
c14u   10.30.10.50:2200 user=bazhou proxy=none
c15u   10.30.10.52:2200 user=bazhou proxy=none

$ printf '%s\n' c14 c15 | parallel --tag -j2 'ssh {} hostname'
c14   CPC-bazho-FAOS8
c15   CPC-bazho-ZVGX8
```

Both match the registry's recorded hostnames, which is plan 32 item 4.4's
own acceptance criterion.

## The islands model, confirmed by a 5-observer union (2026-09-25)

The predicate change above is not just locally convenient — the island
structure is visible in the reachability graph itself. Five observers,
all three islands, swept from c16 and merged:

```
box    island  c00    c14    c15    c16    cj00    UNION
c00    odsp    OPEN   .      .      .      .       OPEN
...    odsp    OPEN   .      .      .      .       OPEN    (c01-c08, c17)
c09    main    .      .      .      .      OPEN    OPEN
...    main    .      .      .      .      OPEN    OPEN    (c10-c13)
c14    sydney  .      OPEN   OPEN   OPEN   .       OPEN
c15    sydney  .      OPEN   OPEN   OPEN   .       OPEN
c16    sydney  .      OPEN   OPEN   OPEN   .       OPEN
cj01-05, cj08-09       .     .      .      .       UNMEASURED
```

**The matrix is BLOCK-DIAGONAL. Zero cross-island OPEN cells in 155
observations.** Every observer sees its own island and nothing else.
That is the strongest available evidence that `island` — not region, not
CIDR — is the right primary key for routing decisions.

UNION: 24/31 OPEN from ≥1 observer; 7 UNMEASURED. The seven `cj*` rows
are **UNMEASURED, never "down"**: cj00 is their own island's observer and
does not reach them either, which is this plan's firewall work (CKP-1/3),
not a Sydney fact.

:trap: **A NEGATIVE CLAIM FROM READING THE CODE IS NOT A MEASUREMENT.**
This session first recorded that the full union *could not* be run from
c16, reasoning that `sweep_remote` ssh's directly to a peer's registry IP
and so would ignore a sea-ProxyJump alias. True of the default path,
false of the one actually offered: `sweep_remote(..., ssh_alias=...)`
exists precisely to dial an observer through a NAMED config entry — which
is what the `c00=c00sea` syntax means. Adding `c00sea`/`cj00sea` blocks
to c16 returned `CPC-bazho-OUQ6D` and `CPC-bazho-P6KXE`: two distinct
identities, no ControlMaster collapse, full union in one run. R-MEASURE
governs one's own negative claims too, and a single dial settled it.

:trap: **`fleet-connect.py` WRITES THE GRAPH, IT DOES NOT ACCUMULATE.**
A bare re-run replaced a committed `bin/fleet-connection.json` holding
c00 and c08 (10/31 each) with three sydney observers — measured data
destroyed by a run that reported success. An island sweep is a PARTIAL
view; fold it in with `fleet-connect.py merge <file>` (newest `at` wins)
rather than letting it become the whole file.
