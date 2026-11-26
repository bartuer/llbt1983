# The 10.30 partition is PROXY-ARP, not routing — and the error message says so

**2026-09-25.** The user asked the obvious question: *"c00 and c09 in same
region but no route!"* That is exactly right, and chasing it found the
mechanism I had twice failed to name.

## The error message was the clue I ignored

    ssh m09wsl
    ssh: connect to host 10.30.5.155 port 2200: No route to host

**`No route to host` is not `Connection timed out`.** Every earlier probe in
this estate reported a *silent drop* — the full timeout, no RST — and I
built two write-ups on that observation. This is different: it comes back
**immediately**, from the local kernel, because the kernel could not resolve
the destination at layer 2.

## The measurement

c00 is `10.30.1.102/17`, so its broadcast domain spans
`10.30.0.0 – 10.30.127.255`. **`10.30.5.155` is inside c00's own subnet.**
The kernel therefore does not route it — it ARPs for it. And:

    ip neigh show dev eth0
    10.30.0.1     lladdr 12:34:56:78:9a:bc  REACHABLE   <- the gateway
    10.30.5.72    lladdr 12:34:56:78:9a:bc  STALE       <- works
    10.30.5.75    lladdr 12:34:56:78:9a:bc  STALE       <- works
    10.30.5.155                             FAILED      <- "No route to host"
    10.30.5.156                             FAILED

Two facts fall out of that table:

1. **Every reachable peer resolves to the SAME MAC** — `12:34:56:78:9a:bc`,
   which is the gateway's. 21 entries share it. So no peer is on the wire
   with us; the gateway answers ARP on their behalf. That is **proxy-ARP**.
2. **The unreachable ones are `FAILED`** — the gateway *declined* to answer.

The route is identical in both cases:

    ip route get 10.30.5.155  ->  dev eth0 src 10.30.1.102   (on-link)
    ip route get 10.30.5.75   ->  dev eth0 src 10.30.1.102   (on-link)

So routing is not the variable. **Whether the gateway proxy-ARPs for an
address is the variable**, and that is a platform policy decision made
per-destination.

## And the target is definitely alive

    helix -> m09wsl:  hostname = CPC-bazho-WI1L1
                      eth0     = 10.30.5.155/17

Same address, answering normally, from a different observer. So `FAILED` is
a statement about **c00's permission to reach it**, not about C09.

## What this corrects

`the-visibility-domain-is-the-project-not-the-subnet.md` was already
withdrawn once (C10 refuted the project theory). Its replacement said the
cause was **unknown**. It is no longer unknown at the mechanism level:

> **The estate partitions the /17 with selective proxy-ARP at the gateway.**

That also explains the two symptoms that looked contradictory:

| symptom | why |
|---|---|
| `No route to host`, instant | ARP never resolved — never left the box |
| silent drop, full timeout | ARP *did* resolve, packet left, policy ate it upstream |

Both are the same policy expressed at different layers, which is why timing
could not separate "nonexistent address" from "filtered address" earlier:
some destinations fail at ARP and some fail past it.

## The rule

**Read the error verb.** `No route to host` / `Network is unreachable` /
`Connection timed out` / `Connection refused` are four different layers and
four different causes, and this estate produces at least three of them:

    refused        something answered and declined      (RST)
    timed out      packet left, nothing came back       (policy drop)
    no route       never left the box                   (ARP/route failure)

I spent two write-ups treating "dark" as one phenomenon. `ip neigh show` is
free, local, and would have separated them on day one.

## Unrelated, same session: `ssh cj00d` NXDOMAIN

    ssh: Could not resolve hostname cpc-bazho-p6kxe.internal.cloudapp.net

That alias resolves to an `internal.cloudapp.net` FQDN, and `fleet-ips.json`
already records why it fails: those names resolve **only inside their own
region's VNet** — each region's resolver answers for its own and NXDOMAINs
for every other. c00 is southeastasia, cj00 is japaneast. **Use the IP
cross-region**; the FQDN is for intra-region peers only, where it is stabler
than a DHCP lease.


---

## The graph now records the errno, and it split the dark set in two

`bin/fleet-connect.py` collapsed EVERY failure into a bare `dark`. That is
the same information loss this note is about, encoded in the tooling. It now
records `why` — the errno class — and one sweep from c00 produced a clean
partition of the 21 dark boxes:

    ok       10
    timeout  14   c10 cj00..cj11 helix
    noroute   7   c09 c11 c12 c13 c14 c15 c16

**Two different mechanisms, and the split is almost regional:**

| why | layer | population | meaning |
|---|---|---|---|
| `timeout` ~6000 ms | L3 | japaneast (10.12), eastasia (10.18) | ARP resolved, packet LEFT, edge filtered it |
| `noroute` ~3060 ms | **L2** | same /17 (10.30) | gateway DECLINED proxy-ARP; packet never left |

### c10 is the case that proves it is not simply "same subnet"

`c10` is `10.30.4.65` — same region as `c09` — yet it reports **timeout**,
not noroute. At layer 2:

    10.30.4.65    lladdr 12:34:56:78:9a:bc  STALE    <- gateway proxy-ARPs
    10.30.5.155                             FAILED   <- it declines

So inside one /17 the gateway proxy-ARPs for some addresses and refuses for
others, and the ones it answers for can still be dropped further upstream.
**Two independent filters, one region.** Any explanation that names a single
boundary — subnet, project, region — is refuted by this row alone.

### What it means for C14-C16

They are `noroute`, which is a statement about **ARP from c00**, not about
whether the address is right. An unassigned address in an ARP-proxied range
would look identical. So the addresses remain UNCONFIRMED — but the failure
is now at a *named layer* rather than an unexplained darkness, and it is the
same failure as c09/c11/c12/c13, which are known-good addresses with live
boxes behind them.

**That is mild evidence FOR the addresses, not against them**: they fail
exactly like known-correct addresses do.
