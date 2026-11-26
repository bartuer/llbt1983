# EXPERIMENT: can hostnames give us cross-region connectivity?  NO — but the negative is worth having

USER HYPOTHESIS 2026-09-25: *"let's design experiment not only use the IP
for inner region, but also use the hostname for cross region! it will
dramatically improve our whole cluster connectivity"*

Worth testing: if `*.internal.cloudapp.net` resolved fleet-wide, helix
could address 31 boxes by a stable name instead of a DHCP lease. It does
not, and the measurements below say exactly where it stops.

## Design — the hypothesis needs TWO independent things

A name-based fix only helps if **both** hold. They are separate layers and
conflating them is how a naming change gets credited (or blamed) for a
routing fact:

    H-RESOLVE   the name resolves from another region
    H-ROUTE     the resolved address is reachable from there

Tested separately, with controls.

## H-RESOLVE — the resolver matrix

Each region runs Azure-provided DNS at the **same offset**, `<block>.254.4`:
helix `10.18.254.4`, cj00 `10.12.254.4`, southeastasia `10.30.254.4`.
All three answer TCP/53 **from helix** — so the servers are reachable
cross-region even when their hosts are not.

Queried directly (raw DNS over TCP and UDP, both agree):

| resolver | cj11 (10.12) | helix (10.18) | c01 (10.30) |
|---|---|---|---|
| `10.12.254.4` | **10.12.0.250** | NXDOMAIN | NXDOMAIN |
| `10.18.254.4` | NXDOMAIN | **10.18.2.161** | NXDOMAIN |
| `10.30.254.4` | NXDOMAIN | NXDOMAIN | NXDOMAIN |

**A clean diagonal.** Every resolver knows its own VNet and nothing else.
`internal.cloudapp.net` is VNet-scoped by design; there is no fleet zone.

:***_BUT_H-RESOLVE_IS_PARTLY_TRUE,_AND_THAT_IS_THE_INTERESTING_HALF. ***
helix CAN resolve a japaneast name — by asking **japaneast's** resolver:

    10.12.254.4  cpc-bazho-uskmo.internal.cloudapp.net -> 10.12.0.250   (from helix)
    10.18.254.4  same name                             -> NXDOMAIN

So cross-region name resolution is achievable today with an explicit
`server=` route, no new infrastructure. The hypothesis is right that the
names are reachable; it is the second half that fails.

## H-ROUTE — and this is where it ends

**The name resolves to the address we already have.** `10.12.0.250` is
exactly what `fleet-ips.json` carries for cj11. DNS returns the same
private IP, so it cannot produce a route the IP does not already give:

    dial by FQDN  -> OPEN     (from cj00)
    dial by IP    -> OPEN     (from cj00)     identical path

**The hostname buys READABILITY, never REACHABILITY.**

## Controls, because a matrix of NXDOMAIN proves nothing on its own

- **Positive**: `10.12.254.4` returns a real A record, so the query path,
  packet format and parser all work. A resolver that answered nothing for
  everything would look identical to a scoping rule.
- **Negative**: `cpc-bazho-zzzzz.internal.cloudapp.net` -> NXDOMAIN, so a
  hit is not an artifact of wildcard resolution.
- **Ambiguity resolved**: `10.30.254.4` returns NXDOMAIN for southeastasia
  names, which could mean *scoping* OR *those boxes are deallocated so have
  no record*. Asking `10.30.254.4` for a **japaneast** box (which provably
  has a record) also returns NXDOMAIN — so scoping is sufficient to explain
  it, and the deallocation question stays open but does not matter here.

## What to actually do with this

1. **Intra-region peer configs SHOULD prefer the FQDN.** It is stable for a
   box's lifetime; the private IP is a DHCP lease. Mesh configs,
   `service-provision.sh` pushes and the `matrix` recipe all dial peers
   inside one region — those are the places a name is strictly better than
   `fleet-ips.json`'s snapshot.
2. **Cross-region MUST stay on the measured IP.** helix drives all 31
   boxes; no name form works from there, and this is not fixable by
   choosing a better name.
3. **If cross-region names are ever wanted**, the mechanism exists: point a
   stub resolver at each region's `<block>.254.4` (all reachable on TCP/53
   from helix). That would give NAMES fleet-wide — but it still would not
   give ROUTES, so it buys ergonomics only. Not worth building until
   something needs it.

:trap: **`<block>.254.4` IS A PATTERN OBSERVED ON THREE REGIONS, NOT A
DOCUMENTED CONTRACT.** Azure's resolver is canonically `168.63.129.16`.
Do not hardcode the `.254.4` form without re-reading `/etc/resolv.conf` on
a box in the target region.
