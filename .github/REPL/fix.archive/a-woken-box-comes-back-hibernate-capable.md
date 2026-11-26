# A woken box comes back hibernate-CAPABLE — the wake undoes the fix

MEASURED 2026-09-26, waking cj02/cj03/cj04/cj05/cj09.

## The loop this closes

Earlier the same day, every box that COULD hibernate was made flat
(`powercfg /hibernate off`). These five were `Hibernated` at the time, so
they were never touched — they were not reachable to touch.

After waking them, measured immediately:

```
BOX   powercfg /a Hibernate
cj02  AVAILABLE
cj03  AVAILABLE
cj04  AVAILABLE
cj05  AVAILABLE
cj09  AVAILABLE
```

**All five came back sleepable.** Waking a box restores it to the state
that put it to sleep, so a wake without a follow-up `hibernate off` is a
timer, not a repair. The estate already recorded the general form of
this (29-D3: *"a wake is TREATMENT, NOT A CURE"*); this is the specific
mechanism for the power half.

:*** SO THE ORDER IS: WAKE, THEN HARDEN, THEN VERIFY. *** Skipping the
middle step returns the box to the fleet looking healthy and scheduled
to disappear again.

Applied and verified across all twelve japaneast boxes:

```
cj00 cj01 cj02 cj03 cj04 cj05 cj06 cj07 cj08 cj09 cj10 cj11
  -    -    -    -    -    -    -    -    -    -    -    -     (no Hibernate)
```

## :trap: `fleet-wake.sh` COULD NOT WAKE THESE, AND THE REASON WAS A NAME

`SUBMIT_FAILED` on 5/5, plus `POWER=?` on every row. Two symptoms, two
bugs, both in the alias→API name mapping:

1. **Our aliases are ZERO-PADDED; the control plane's ids are not.**
   `cj02` uppercased is `CJ02`, which matches no box — the API calls it
   `CJ2`. The `c`-series IS padded there (`C09`), so a blanket strip is
   also wrong; only the `cj` series differs.
2. **`$LIVE` is keyed LOWERCASE** (the script's own filter lowercases
   `box`) while `fleet.py start --box` wants UPPERCASE. The first fix
   canonicalised to uppercase and the lookups still missed.

The second bug was caught only because the dry run STILL printed
`POWER=?` after the "fix" — the verification that would have been
skipped by trusting the edit.

:*** `POWER=?` IS NOT COSMETIC — IT CHOSE THE MECHANISM BLIND. ***
`fleet-wake.sh` picks `fleet.py start` vs a WinRM wake BY POWER STATE,
and its own header says *"DO NOT GUESS -- MEASURE FIRST"*. With the
lookup broken it guessed on every row while printing a `?` that reads
like a cosmetic gap.

## Grade the port, not the accept

`START_ACCEPTED` came back for all five, which proves only that the API
took the request. The ladder is

    hibernated -> VM running -> systemd -> sshd bound

and the API returns after the first arrow. Verified by a real dial from
an in-region peer:

```
cj02 CPC-bazho-TIUWJ   cj03 CPC-bazho-O8YT8   cj04 CPC-bazho-WDPYH
cj05 CPC-bazho-L9RPO   cj09 CPC-bazho-TH36B
```

:trap: **GRADE FROM A PEER THAT CAN SEE THE PORT.** c01 reports
`running-but-2200-not-visible-here` for every japaneast box — correct,
not a fault. A driver outside the region cannot confirm the last rung.

## Before waking, confirm the box is actually asleep

The `power` field has been measured wrong in BOTH directions today
(`an-active-rdp-session-is-why-the-fabric-says-hibernated.md`), so
`Hibernated` alone does not justify a wake. These five were confirmed by
TWO independent sources: dark to a real ssh dial from an in-region peer
AND `Hibernated` in the control plane. That agreement is what made the
wake a repair rather than a guess.


## COMPLETION 2026-09-26 11:10Z — 29/29 CONFIRMED FLAT

Every box in the fleet has now been measured `FLAT=True` at least once:

```
southeastasia  c00-c17  17/17   (each confirmed; see note on flapping)
japaneast      cj00-cj11 12/12  (powercfg /a shows no Hibernate)
```

:trap: **NO SINGLE SWEEP SHOWS 17/17, AND THAT IS THE NETWORK, NOT THE
POWER CONFIG.** Consecutive runs minutes apart returned different
`UNMEASURED` sets:

```
run 1   UNMEASURED: c11 c12 c13 c15 c17
run 2   UNMEASURED: c13 c15 c17
run 3   UNMEASURED: c08 c11
targeted re-dial of each   ->  FLAT=True, every one
```

The membership moves; the verdict for any box that ANSWERS is always
`OK`. So the partial results are a REACHABILITY artifact. Chasing them
as power faults would mean repeatedly "repairing" boxes that are already
correct — which is precisely why `NO DATA` was split out of the "can
sleep" count rather than left in it.

**To close a sweep, re-dial the UNMEASURED set** (`nosleep --boxes
<list>`) rather than re-running the whole fleet and hoping for a clean
pass. Two targeted calls closed all five stragglers here.

The flapping itself is a SEPARATE open question. With hibernation now
off fleet-wide, a box that still disappears has a different cause, and
the power layer can be excluded from that investigation.
