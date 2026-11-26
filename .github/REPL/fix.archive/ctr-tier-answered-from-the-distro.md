# `-t ctr` answered from the DISTRO — and the benchmark said "no difference"

MEASURED 2026-09-19, prompted by "now we have ssh access to container, the
provision check can be more efficient".

## The bug

```
ssh -G c02wsl   ->   hostname c02wsl          <- the ALIAS, unresolved
                     proxycommand ssh -q -W 127.0.0.1:2200 C02win
```

`fleet-ssh.sh`'s `-t ctr` read `HostName` from the box's own wsl block and
dialled `<that>:2222`. But on this driver the real address is in the
**ProxyCommand**, not in `HostName` — so it dialled `c02wsl:2222`, which
ssh resolved straight back through the relay to the **distro**.

Every container probe answered as the distro, with no error:

```
-t ctr   hn=CPC-bazho-PMBMN   os=PRETTY_NAME="Ubuntu 26.04.1 LTS"
-t wsl   hn=CPC-bazho-PMBMN   os=PRETTY_NAME="Ubuntu 26.04.1 LTS"   <- IDENTICAL
```

This is the **exact** failure `SKILL.md` already records for `-t win`,
recurring on a different tier.

## The measurement it corrupted

I benchmarked the two routes and reported ~no difference:

```
wsl+docker exec 5.2s    -t ctr 5.0s     "noise, not worth it"
```

**I was benchmarking the distro against itself.** A ~0 delta is precisely
what that produces, and it read as a clean refutation of the user's
premise. After the fix:

```
fields   wsl+docker exec   -t ctr    speedup
     1   5627ms            582ms      9.7x
     4   5627ms            569ms      9.9x
     8   6095ms            653ms      9.3x
```

**~10x, and flat in field count.** `docker exec` needs a full relay hop
(ProxyCommand → Windows → WSL) before it can fork anything; `-t ctr` dials
the container's `:2222` on the mesh IP directly. The gap is the *relay*,
not the fork — which is why adding fields barely moves either arm.

## The fix

Prefer the **inventory IP** (`bin/fleet-ips.json`), which is an address by
construction, falling back to `ssh -G` only when the inventory is absent.

## Traps

:trap: **`ssh -G` DOES NOT ALWAYS YIELD AN ADDRESS.** For a relay-routed
host it echoes the alias and puts the address in `proxycommand`. Code that
treats `hostname` as dialable is correct on a direct host and silently
wrong on a proxied one.

:trap: **A BENCHMARK OF THE WRONG TIER IS NOT SLOW, IT IS MEANINGLESS** —
and it looks like a legitimate negative result. "No difference" was the
most dangerous possible output here, because it argued for abandoning a
real 10x win.

:trap: **THE CONTROL WAS ALREADY WRITTEN DOWN.** `SKILL.md` says ctr and
wsl must DISAGREE, and shows the `ctr` hostname suffix as the proof. I ran
the benchmark first and the assertion second. `bench/ctr-bench.sh` now
GATES on it: the tier must land (`*ctr` suffix) before a single timing is
taken, mutation-tested to exit 1 when it does not.

## Where it is used

`recipes.sh harness-ctr` — the fast path. `recipes.sh harness` deliberately
KEEPS `docker exec`: it must answer on a box whose container sshd is down
(`h1_2222` exists to detect exactly that), and a `-t ctr` sweep of such a
box returns `(unreachable)` for every field, losing the columns that say
why. A gate that cannot report on a broken container is not a gate.
