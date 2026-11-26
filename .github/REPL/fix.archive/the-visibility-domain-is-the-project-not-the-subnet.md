# WITHDRAWN 2026-09-24: "the visibility domain is the PROJECT" is NOT SUPPORTED

> **Read the retraction at the bottom before using anything in this file.**
> The measurements below are real; the *explanation* they were given does
> not survive a wider scan.

# (original title) The visibility domain is the devcenter PROJECT, not the subnet

**2026-09-24.** I recorded earlier today that 10.30.0.0/17 contains "two
disjoint visibility domains" and left the cause unknown. It is now measured,
and the boundary is **not** the network — it is the Dev Center **project**.

## The control that settles it

The tempting theory is "different subnets are filtered". It is wrong, and one
probe kills it. C08 and C09 are in the **same /24**:

    c00 -> 10.30.5.75  (C08, project ODSP)             :2200 OPEN (114 ms)
    c00 -> 10.30.5.155 (C09, project OfficeAIPlatform) :2200 drop (3118 ms)

Same subnet, opposite results. The variable that tracks the outcome is the
project:

| driver | project | ODSP boxes | OfficeAIPlatform boxes | Sydney boxes |
|---|---|---|---|---|
| c00 | ODSP | reachable | **dropped** | dropped |
| helix | OfficeAIPlatform | dropped | reachable | dropped |

## It is a DROP, not a refusal, and it is port-selective

Timing distinguishes the mechanism. A closed port returns RST immediately; a
policy drop costs the full timeout:

    c00 -> 10.30.4.65 :5985   OPEN  (112 ms)
    c00 -> 10.30.4.65 :2200   drop  (12034 ms)

**Same host, same path, same instant.** So this is not routing (the route
resolves identically to a working box) and not the host firewall.

Mapping every port from c00 to a cross-project box, exactly two pass:

    :135   OPEN  (112 ms)      RPC endpoint mapper
    :5985  OPEN  (112 ms)      WinRM
    :22 :445 :2200 :2222 :3389 :47001   all drop (~6 s)

The estate permits **cross-project management traffic (WinRM/RPC) and nothing
else**. That is a coherent platform policy, not a misconfiguration.

## The host firewall is innocent — verify before blaming it

C10's own rules are correct and I nearly "fixed" them:

    fleet-mesh-2200   Profile: Any   Action: Allow   Enabled: True
    scope             10.30.0.0/255.255.0.0      <- INCLUDES c00 (10.30.1.102)
    listener          0.0.0.0:2200               <- bound on all interfaces
    .wslconfig        networkingMode=mirrored, vmIdleTimeout=-1

Every host-side condition for accepting c00 is satisfied. The packets never
arrive. Widening that rule, or re-running the bootstrap "to fix the
firewall", would have changed nothing and produced a convincing green.

## Consequences

1. **No single host can enumerate the fleet.** Any inventory sweep must union
   results from one driver per project. A scan from one vantage point reports
   other projects' boxes as non-existent — which is exactly how "8 boxes not
   yet created" happened, when five existed and one was fully provisioned.
2. **WinRM is the only cross-project channel**, which is why `wsl-wake.sh`
   works across the boundary while ssh does not. That is not luck; `:5985` is
   one of the two ports the policy permits.
3. **C14–C16 (project Sydney) are almost certainly NOT "wrong addresses".**
   Both of my vantage points sit in ODSP and OfficeAIPlatform, so a Sydney
   box is predicted to be dark from both *even when its address is correct*.
   The empty /24 scan is exactly what this policy produces. Settling it needs
   a driver inside Sydney, or the boxes dialling out — not another scan.
   (`c14-c16-unresolved-not-wrong.md` guessed at "a third domain"; this is
   the mechanism.)

## A timing caveat I nearly turned into a second wrong claim

I first read the drop latencies as a fingerprint that could tell
"nonexistent address" apart from "cross-project drop". It cannot. Measured
against a deliberately nonexistent address as the control:

    10.30.99.99  (no such host)      drop (3117 ms)
    10.30.10.50  (C14, Sydney)       drop (3117 ms)
    10.30.5.155  (C09, cross-proj)   drop (3124 ms)

**Indistinguishable.** The 12 s reading quoted above comes from a different
path (a longer `timeout` budget), not from a different network behaviour --
the drops all consume whatever budget they are given.

So timing separates **RST from drop**, which is real and useful. It does
NOT separate *kinds* of drop. C14-C16 therefore stay UNRESOLVED: this note
explains why they are dark without needing them to be wrong, but it does
not prove the addresses are right.

## The rule

**When a probe fails, measure whether the failure is a REFUSAL or a DROP.**
A RST means "I am here and declining"; silence for the full timeout means "a
policy ate the packet and the host never saw it". Those have completely
different fixes, and the millisecond count is free evidence that separates
them. I spent three separate investigations treating drops as host problems
because I never timed the failure.


---

# RETRACTION — the project was a coincidence, not a boundary

Asked "why can't different-project boxes talk to each other?", I went to
confirm the mechanism and **broke my own conclusion instead.**

## What killed it

The project theory predicts that a cross-project box is unreachable. But
**C10 (`10.30.4.65`, OfficeAIPlatform) answers `:135` and `:5985` from c00
in 113 ms** — same project as the "invisible" C09, opposite result.

So I scanned the address space instead of reasoning about it:

    c00 -> 10.30.4.2 .4 .6 .12 .13 .64 .66   ALL OPEN on :5985

Those are **not our boxes**. An entire neighbouring subnet answers. The
partition is not "our project vs theirs".

## What the address space actually looks like

Full sweep of `10.30.5.0/24` from c00, contiguous runs:

    .3  - .147   OPEN  (with three small gaps)
    .148 - .254  dark  (107 hosts, no exceptions)

A hard edge at **`.148`** — which is *not* a subnet-mask boundary (not
/25, not /26, nothing lands there). C09/C11/C12/C13 sit at `.155`-`.158`,
inside the dark block. C08/C03 sit below it and answer.

An edge at a non-power-of-two rules out CIDR filtering. It looks far more
like a **DHCP allocation range** than an ACL.

## ANSWERED 2026-09-25 — it is SELECTIVE PROXY-ARP at the gateway

This section said the cause was unknown.  It is now measured, and the
user's question ("same region but no route!") is what forced it:

    ip neigh show dev eth0
    10.30.5.72    lladdr 12:34:56:78:9a:bc  STALE    <- works
    10.30.5.75    lladdr 12:34:56:78:9a:bc  STALE    <- works
    10.30.5.155                             FAILED   <- "No route to host"

**Every reachable peer resolves to the SAME MAC** -- the gateway's, 21
entries sharing it.  No peer is on the wire with us; the gateway answers
ARP on their behalf.  The unreachable ones are `FAILED`: the gateway
DECLINED.  The route is on-link and identical either way, so routing was
never the variable.

Full write-up, including why `No route to host` and a silent timeout are
the same policy at two different layers:
`the-partition-is-proxy-arp-not-routing.md`

## The original (superseded) statement of the question

**I do not know why two boxes in one /24 cannot reach each other.**

Candidates I cannot separate from here:
- a DHCP scope boundary with different routing per pool
- per-VNet address ranges that merely *look* contiguous
- an NSG whose rule happens to fall near `.148`
- **the high range may simply be sparsely populated** — and this one is
  serious, because timing cannot rule it out:

      10.30.5.147 (known OPEN)     114 ms
      10.30.5.155 (C09, ours)     3117 ms
      10.30.5.200 (likely empty)  3117 ms
      10.30.99.99 (no subnet)     3121 ms

  C09 is **indistinguishable from an address with nothing on it.**

## What survives, and what does not

SURVIVES (directly measured, re-verified):
- c00 and helix reach **disjoint sets** on `:2200`.
- The drop is silent (full timeout), not a refusal.
- **The target's host firewall is innocent** — C10 allows `10.30.0.0/16`
  on 2200, listener bound, and packets still do not arrive.
- Therefore: **no single host can enumerate the fleet.** Sweeps must union
  two drivers. This is the operationally important part and it is unchanged.

DOES NOT SURVIVE:
- "the boundary is the Dev Center project" — C10 refutes it.
- "exactly `:135` and `:5985` survive cross-project" — true *for C10*, false
  for C09/C11/C12/C13, which are dark on every port.

## The lesson, which is the same one a third time

I had a real correlation (ODSP reachable / OfficeAI not) across a *small*
sample that happened to be ordered by address, and I named a mechanism.
The refuting test was cheap — **probe an address I have no interest in** —
and it took a user asking "why?" for me to run it.

A boundary hypothesis is only tested by probing the space *around* the
boundary, not the members you already care about.
