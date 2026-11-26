# `recipes.sh matrix` reported 0/10 on a fleet that was 100/100

MEASURED 2026-09-23, closing plan 26 item 5.4. Three faults in one
probe, and the third only became visible once the first two were fixed.

## The symptom that started it

Right after four new boxes were given their mesh keys, the square read:

```
FROM  c00 c01 c02 c03 c04 c05 c17 c5-72 c5-73 c5-75  OK
c00   .   o   o   o   o   o   X   X     X     X      6/10
...
c17   X   X   X   X   X   X   X   X     X     X      0/10
c5-72 X   X   X   X   X   X   X   X     X     X      0/10
```

A dark **row** *and* a dark **column** for each new box — which the
recipe's own legend reads as "cannot dial out" AND "cannot be reached".
The most alarming shape the square can produce.

**It was wrong.** A direct per-box loop, each box dialling all ten by
the alias its own config defines, returned `10/10` from every box —
**100/100**. The mesh was perfect; the probe was lying.

:trap: **A PROBE THAT MIS-RENDERS THE MESH IS WORSE THAN NO PROBE.**
This one would have sent a reader to rebuild a healthy fleet. The
control that settled it cost one loop and no changes.

## Fault 1 — the peer alias was spelled the way the LIST is keyed

The box list is `cNN` (that is the `fleet-ips.json` key form), and the
probe built its peer as `${p}$suffix` → `c5-72wsl`. But a box's **own**
generated peer config — written by `fleet-mesh-keys.sh` from
`fleet.py meshconfig` — defines `m5-72wsl`. The dial missed a config
that had never heard of that name.

The `c`→`m` swap already existed one line below, on the **source** dial
(`${src/#c/m}wsl`). It had simply never been applied to the **peer**.

## Fault 2 — the `wsl` tier hopped through the container

Both tiers ran their dial inside `docker exec <ctr>`. So a box whose
container was down read `X` on every column *even when its distro
answered perfectly* — a **container** fact rendered as a **mesh** fact.

`-t wsl` asks about the distro, so it must dial from the distro. `-t
ctr` keeps the hop, because the container is its subject. The fix is a
per-tier branch, not a blanket removal.

## Fault 3 — the one that only appeared after fixing 1 and 2

The first corrected run rendered **every cell `?`** — worse than the
bug being fixed. Traced with `set -x` on the remote:

```
+ timeout 12 ssh ... m17wsl true
rc=0                      <- the dial WORKED
(next line never ran)     <- and the script ended here
```

The probe arrives on the remote shell's **stdin** (`bash -s`), so a
bare `ssh` inside the loop **consumes the rest of the script**. The
first peer dialled fine and everything after it vanished, so the probe
printed nothing and the renderer filled `?`.

Fixed with `ssh -n … </dev/null`.

:trap: **REMOVING A WRAPPER CAN EXPOSE A BUG THE WRAPPER WAS
ACCIDENTALLY HIDING.** `docker exec` had been shielding stdin for
years — for a reason completely unrelated to why it was there. Fault 3
was latent the whole time and only fault 2's fix could reveal it.

This is the same `</dev/null` trap `fleet-ssh.sh` documents at length
for probes piped over stdin. It bit here in a script that had never
needed it, which is exactly why it was not already guarded.

## After

```
FROM  c00 c01 c02 c03 c04 c05 c17 c5-72 c5-73 c5-75  OK
c00   .   o   o   o   o   o   o   o     o     o      10/10
...   (all ten rows identical)                       10/10
```

**100/100**, matching the ground-truth loop exactly.

## Mutation-tested, because a square that cannot fail proves nothing

Pointed one column at an unreachable box:

```
FROM  c00 c01 c99  OK
c00   .   o   X    2/3
c01   o   .   X    2/3
c99   ?   ?   ?    0/3
```

Exactly one dark **column** for the dead peer, and a `?` **row** for the
source that could not be reached at all. The two states stay distinct —
which is the whole reason the legend carries both. `-t ctr` re-run
green 3/3, so the tier that still hops through the container is
unaffected.

## The generalisable rule

Three different bugs, one shape: **the probe and the thing it probes
disagreed about a name or a channel.**

- fault 1: the probe's name for a peer ≠ the box's name for it
- fault 2: the probe's tier ≠ the tier it claimed to report on
- fault 3: the probe's transport ate the probe

When a sweep reports a failure, run the cheapest possible direct
control **before** believing it. Here that was one loop, and it
inverted the conclusion completely.
