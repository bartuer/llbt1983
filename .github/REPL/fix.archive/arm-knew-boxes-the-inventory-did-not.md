# ARM listed 12 boxes the inventory had never heard of

**MEASURED 2026-09-24**, while recovering cj11 after a manual start.

```
grep -icE 'cj|japan' .github/REPL/fix.archive/inventory.tsv   ->  0
python3 bin/fleet.py live        (run from cj00)              ->  12 CJ boxes,
                                                                  all "Running"
```

The entire japan east region — twelve boxes, eleven of them provisioned
to `VERDICT=READY 13/13` by plan 25 — existed in ARM, in `~/.ssh/config`,
in `bin/fleet-ips.json` and in two plan docs, and **not once** in
`inventory.tsv`.

## Why that is worse than a documentation gap

`inventory.tsv` is not a list. It is the **target resolver for every
control-plane verb**. `fleet.py` looks a box up there before it can act
on it, so a missing row is not "a box nobody wrote down" — it is a box
**nobody can restart**:

```
$ fleet.py restart --box CJ11 --project OMRPremium
fleet: inventory has no unique OMRPremium/CJ11 row
```

…on a box the *same tool* had listed as `Running` sixty seconds earlier.

> **The fleet was fully operable by ssh and completely unmanageable by
> ARM, and nothing surfaced the difference until a box went dark.**

Every other check passed the whole time. `box-ready.sh`, `service-ready.sh`
and `harness-ready.sh` all discover through `~/.ssh/config`, which had the
aliases. The gap only appears when you need the *control plane* — which is
exactly when the box is already broken and you have the least patience.

## :trap: THE NAMES DO NOT MATCH, AND A GUESS WOULD HAVE MISSED

ARM calls them `CJ0 … CJ11`. Everything else in this repo — ssh aliases,
plan 25, the peer sub-plans — uses `cj00 … cj11`, zero-padded.

```
ARM:   CJ0  CJ1  CJ2 …  CJ9  CJ10  CJ11
ours:  cj00 cj01 cj02 … cj09 cj10  cj11
```

So `CJ00` does not exist and a hand-typed row would have silently created
a second, wrong identity. The rows were derived from `fleet.py live`
output — project, pool, sku, vcpu, memGB straight from the API — rather
than typed.

## The fix

Twelve rows appended, gateway `10.12.0.1`, standard `2200`/`2222`:

```
32 data rows -> 44
```

`fleet.py restart --box CJ11` then returned `RESTART_ACCEPTED` on the
first try.

## The rule

**A box that can be reached is not the same as a box that can be
managed.** When a region is added, add it to `inventory.tsv` in the same
change that adds its ssh aliases — the aliases make it *usable* and the
inventory makes it *recoverable*, and the second only matters on the day
everything else has already failed.

Cheap check, worth running after any region change:

```bash
# every box the API knows, that the inventory does not
comm -13 <(grep -vE '^#' inventory.tsv | cut -f2 | tr 'A-Z' 'a-z' | sort -u) \
         <(fleet.py live | jq -r .box | tr 'A-Z' 'a-z' | sort -u)
```
