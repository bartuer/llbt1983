# Read the error VERB before you reason about the timing

**2026-09-25.** One session produced four separate write-ups about why parts
of this fleet are unreachable, and **three of them were wrong or
incomplete**. The information that would have settled it was in the error
message the whole time.

## The sequence

| # | claim | how it died |
|---|---|---|
| 1 | "the −20 addresses are the real ones" | `:5985` answers on 100+ hosts in this /17 — the probe had a base rate near 1 |
| 2 | "8 boxes were never created" | they existed; c00 simply could not route to them |
| 3 | "the visibility domain is the PROJECT" | C10 is same-project and reachable; a neighbouring subnet of boxes that are not ours answers too |
| 4 | "cause unknown" | it was knowable in one command |

Each correction cost a round trip with the user, and each hypothesis was
plausible enough to survive a casual look.

## What actually settled it

    ssh m09wsl
    ssh: connect to host 10.30.5.155 port 2200: No route to host

**`No route to host` is not `Connection timed out`.** It returns
immediately, from the local kernel, because the destination was never
resolved at layer 2. Every earlier probe had reported the *other* thing —
a silent drop consuming the full timeout — and I had generalised "dark" into
one phenomenon.

    ip neigh show dev eth0
    10.30.5.72    lladdr 12:34:56:78:9a:bc  STALE    <- works
    10.30.5.75    lladdr 12:34:56:78:9a:bc  STALE    <- works
    10.30.5.155                             FAILED   <- "No route to host"

Every reachable peer resolves to **one MAC — the gateway's** (21 entries
share it). Nobody is on the wire with us; the gateway proxy-ARPs, and for
some addresses it declines. `ip route get` is identical either way, so
routing was never the variable.

## Three verbs, three layers, three causes

| message | layer | meaning |
|---|---|---|
| `Connection refused` | 4 | something answered and DECLINED (RST) |
| `Connection timed out` | 3 | packet LEFT; policy dropped it upstream |
| `No route to host` | **2** | it never left; ARP/route unresolved |

This estate produces all three, and they are **not interchangeable**. Once
`fleet-connect.py` recorded the errno, the 21 dark boxes split cleanly:

    ok       10
    timeout  14   c10 cj00..cj11 helix
    noroute   7   c09 c11 c12 c13 c14 c15 c16

**c10 is the row that matters**: `10.30.4.65`, same region as c09, yet
`timeout` not `noroute` — the gateway proxy-ARPs for it and something
*upstream* drops the packet. So inside one /17 there are **two independent
filters**. Every single-boundary story (subnet / project / region) is
refuted by that one row.

## The rule

**Before theorising about why a host is dark, read the verb, and run
`ip neigh show`.** Both are free, local, need no second observer, and
separate cases that timing provably cannot.

The deeper habit this violates: I treated "dark" as an observation when it
is a *category* — a bucket into which at least three distinct mechanisms
had been collapsed by my own tooling. **A tool that renders every failure
with one word will teach you that every failure has one cause.** That is
why the collector, the remote dialler and the route table were all changed
to carry the errno: the fix is not to remember harder, it is to stop
destroying the evidence at capture time.

## What it still cannot do

`noroute` does **not** mean the address is wrong. A known-empty address
produces byte-identical output from every observer available:

    observer   C14 (10.30.10.58)   EMPTY (10.30.10.99)
    c00        noroute 3075ms      noroute 3066ms
    helix      timeout 6006ms      timeout 6006ms
    c09        noroute 3068ms      noroute 3074ms

So the sharper instrument narrowed the question — the darkness has a named
layer now — without answering it. **Knowing the mechanism is not the same
as knowing the fact**, and saying so is cheaper than a fifth wrong
write-up.
