# One /17, two disjoint visibility domains — and a plan that closed on it

**2026-09-24.** Plan 26 closed Goal G1 with "4 live, 8 not yet created".
All 18 boxes existed and were Running the whole time. Five of the eight
"missing" ones had a live sshd. One of them (C10) was **fully provisioned**
and had been for days.

## The measurement that was never taken

Every scan in that plan ran from c00. Plan decision 26-D1 made that
explicit and made it sound rigorous:

> **DRIVE FROM THIS BOX, NOT FROM HELIX.** This driver is inside 10.30, so
> every target is one hop on the local /17.

True, and it is exactly what hid the problem. Being *inside* the subnet was
treated as proof of reaching all of it. Measured:

    target          c00      helix
    10.30.5.75      OPEN     OPEN
    10.30.4.65      dark     OPEN
    10.30.5.155     dark     OPEN
    10.30.5.156     dark     OPEN

c00 sees four boxes on `:2200`. helix sees five. **The sets do not
intersect.** A `:2200` sweep of the full 10.30.0.0/17 from each host
returns a different answer, and neither is the fleet.

So "dark" never meant "not provisioned". It meant "not routable *from the
one host that happened to be asking*".

## Why no gate caught it

The plan did have a test_tool on G1, and it did re-run the scan — "at two
concurrencies". That varies the wrong axis. Concurrency was never the
confound; the **viewpoint** was. Re-running a biased probe more carefully
reproduces the bias with higher confidence.

This is the same failure as 26-F2 (`(unreachable)` was a missing ssh alias,
not a dead region) one layer down the stack: F2 was a missing **alias**,
this is a missing **route**, and both render as a column of dark rows that
looks like a dead fleet.

## The rule

**A negative result from a single vantage point is not a negative result.**
Before recording "absent", "dark", or "does not exist", probe from a second
host that has no reason to share the first one's blind spot. If the two
disagree, you have measured the *network*, not the target.

Corollary for this estate: **no single host can see the whole fleet.** Any
inventory sweep must union results from at least c00 and helix. The
WebView2 payload had to travel `m08 -> driver -> helix -> C09` for exactly
this reason — the source and destination could not see each other.

## Related

- `a-port-that-is-open-fleet-wide-is-not-a-discriminator.md` — the *other*
  half of the same incident: `:5985` answers on 100+ hosts in this /17, so
  it confirmed a wrong address hypothesis. Use `:2200`, which only
  `box-bootstrap.sh` creates.
- `the-403-was-network-egress-not-identity.md` — same shape a third time: a
  token returned 200 from helix and 403 from c00, and three hypotheses
  about *identity* were tested before anyone varied the *host*.

Three instances now of one failure mode: **a property of the probe reported
as a property of the world.** The cheap defence is always the same and is
always skipped — run the control that could have produced the opposite
answer.
