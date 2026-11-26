# Cross-region box-to-box is OPEN — and the "10.30 is filtered" theory is dead

MEASURED 2026-09-25, prompted by *"let's try to ping or connect cj11 <-> c11
directly"* — a japaneast box and a southeastasia box, no helix in the middle.

## The link works, both ways

    cj11 (10.12.0.250, japaneast)  ->  c11 (10.30.5.156, southeastasia)
    c11                            ->  cj11

    :2200   OPEN both directions, real ssh login both directions
    :2222   ASYMMETRIC -- c11's container answers, cj11's does not
    ICMP    100% loss both ways (filtered fleet-wide; not a signal)

    latency     109-110ms, 5/5 samples, remarkably stable
    throughput  64MB in 3816ms = 16 MB/s

Route is a plain next hop, no relay, no tunnel:

    cj11: 10.30.5.156 via 10.12.0.1 dev eth0
    c11:  10.12.0.250 via 10.30.0.1 dev eth0

## :trap: TRANSPORT SYMMETRY IS NOT TRUST SYMMETRY

The first login attempt was asymmetric in a way the port dial could not see:

    c11  -> cj11   LANDED=CPC-bazho-USKMO      <- worked
    cj11 -> c11    Permission denied (publickey)

Read as a firewall or an `authorized_keys` problem on c11, this sends you to
fix the wrong box. **cj11 had no private key at all** — `/root/.ssh/` held
`authorized_keys` and nothing else, because cj11 died mid-provision on
Sep 23 before the mesh identity was delivered
([`a-clean-box-with-no-boot-task-cannot-be-restarted.md`](a-clean-box-with-no-boot-task-cannot-be-restarted.md)).

So the box could be *dialled* but could not *dial*. One `scp` of `nx.rsa`
(fingerprint `SHA256:tfMXq7EYMjsoZuOB5`, identical on helix, cj00 and c11 —
one shared mesh identity) fixed it, and the failing direction then landed.

**Grade a link in BOTH directions and with a real login.** A port dial
proves the path; only the login proves the credential, and they fail
differently.

## THE BIG ONE: "10.30 is filtered, not unrouted" is REFUTED

An earlier finding in this repo — recorded when helix could not reach any
10.30 box — concluded the southeastasia block was *policy-filtered*, since
helix routed 10.30 and 10.12 via the same next hop yet only 10.12 answered.

That conclusion is wrong, and the correct reading is duller:

| target | helix | cj00 |
|---|---|---|
| c09 c10 c11 c12 c13 | **OPEN 5/5** | **OPEN 5/5** |
| c00 c01 c02 c03 c17 | dark 5/5 | dark 5/5 |

Two observers in two different regions agree on all ten. If a policy were
filtering the 10.30 block, an observer *inside* another region would not
reach the same five and miss the same five. **The dark boxes are simply not
running.** The reachable ones answer from everywhere.

:***_THE_ORIGINAL_MEASUREMENT_WAS_HONEST;_THE_INFERENCE_WAS_NOT. ***  At
the time, ZERO 10.30 boxes answered, and "same next hop, different outcome"
really did look like policy. What was missing was a second observer and a
box that was actually up — the fleet came up later the same day and the
theory died immediately. A uniform negative supports many theories, and the
dullest one (nothing is listening) is the one to hold until a positive
case distinguishes them.

## Consequence for the fleet

Cross-region box-to-box needs **no relay, no tunnel, no helix hop**. That
makes the mesh a real N×N at 16 MB/s between regions, so
`broadcast`/`rsync` between a japaneast and a southeastasia peer is a
direct path — which is what `recipes.sh broadcast` already assumes for
intra-region peers and can now assume across them.

The remaining constraint is naming, not routing: `internal.cloudapp.net`
is VNet-scoped, so a cross-region dial must use the **IP**
([`hostname-cross-region-experiment.md`](hostname-cross-region-experiment.md)).
