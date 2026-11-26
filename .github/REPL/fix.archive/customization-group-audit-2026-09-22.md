# Customization-group audit — plan 23 item 7.1

Generated 2026-09-22T12:12Z from `CPC-bazho-RP0DF` by `bin/customization-audit.sh`.
Endpoint: `72f988bf-86f1-41af-91ab-2d7cd011db47-devcenter-sgimoplppxaka-dc.westus3.devcenter.azure.com`  ·  project `ODSP`

Graded per box (R-FLEET) — never a fleet verdict.  `dirty` means a
retained task log contains one of: relay IP, a PRIVATE KEY block,
`relay.key`, `PrivKeyB64`, or `fleet-tunnel`.

| box | groups | dirty groups | verdict                                                 |
|-----|--------|--------------|---------------------------------------------------------|
| C01 | 63     | 5            | **DIRTY** — svreach1 svbanner1 tun1 tun2 restart-tunnel |
| C02 | 8      | 1            | **DIRTY** — c02tun                                      |
| C03 | 41     | 0            | clean                                                   |
| C04 | 13     | 0            | clean                                                   |
| C05 | 11     | 0            | clean                                                   |
| C06 | 15     | 0            | clean                                                   |
| C07 | 4      | 0            | clean                                                   |
| C08 | 4      | 0            | clean                                                   |
| C00 | 0      | 0            | no groups retained                                      |
| C17 | 0      | 0            | no groups retained                                      |

**Totals: 10 boxes, 159 retained groups, 6 dirty.**

## What the dirty groups actually contain

VERIFIED by reading `C02/c02tun` directly, 2026-09-22 — not inferred
from the pattern match:

```
1 x 47.77.236.244          the relay IP the investigation named
1 x BEGIN<<RSA PRIVATE>>KEY   *** LIVE KEY MATERIAL ***   (marker broken
                             so this file cannot trip the secrets hook)
3 x fleet-tunnel
1 x relay.key
```

**The private key block is the finding that matters.** An IP expires
when the host is decommissioned; a key does not. `fleet.py`'s `v_run`
docstring already warned that the command is echoed VERBATIM into the
log and retained by the service — this is that warning, realised, and
it is fetchable by anyone holding a dataplane token for this project.

`git grep` can never see this. It is service-side state, which is
precisely why plan 23 separates G4 (the repo is clean) from G5 (the
uploaded artifacts are clean) and says closing G4 and declaring
victory is the most likely way the plan fails its contract.

## Reproducibility

Two runs, same answer — the `:test_tool:` criterion for item 7.4:

| run | scope       | groups | dirty | names                                              |
|-----|-------------|--------|-------|----------------------------------------------------|
| 1   | all boxes   | 159    | 6     | svreach1 svbanner1 tun1 tun2 restart-tunnel c02tun |
| 2   | C01 C02 C03 | 112    | 6     | identical                                          |

## Cross-checked from a second box

RE-RUN 2026-09-22 from **c04** (`CPC-bazho-0U0P5`), the other box
holding a Windows `az login`, independently of c01:

> 10 boxes, 159 retained groups, 6 dirty — C01 (5), C02 (1) — **identical**.

That matters for the scope caveat below: the ten-box limit is NOT a c01
permission artifact. Two different boxes, same identity, same answer.

## Scope — what this table does NOT say

Ten boxes answered. The inventory carries **31**. The rest returned no
groups to this identity, which is NOT the same as "they are clean":
a box in another project, or one this login cannot see, is simply
**unmeasured**. R-FLEET forbids reading these ten rows as a fleet
verdict, and any report to the investigation must say so.

## The route, per box

Deletion is not available: `DELETE` returns **HTTP 405**, there is no
cancel verb, and a restart does not clear the queue (measured
2026-09-11). So for the two dirty boxes:

| box | dirty | recommended route                                                                                                                                                                     |
|-----|-------|---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| C01 | 5     | **(b) delete the box** — it carries a private key in a retained log, and it is also this session's own jump box, so schedule the replacement first (plan 20 has create-before-delete) |
| C02 | 1     | **(b) delete the box** — same reason, one group                                                                                                                                       |

Route (a) — ask the Dev Center service owners to expire the groups —
stays the fallback where deletion is not possible.
:trap: the queue is PER BOX and SHARED ACROSS TEAMS; C01 was observed
holding another team's group. Route (a) must not request a purge that
clears somebody else's work.

## Re-run it

```bash
bash bin/customization-audit.sh              # every box
bash bin/customization-audit.sh C01 C02      # named boxes
OUT=/tmp/audit.md bash bin/customization-audit.sh
```

Needs a Windows-tier `az login` on the box you run it from. MEASURED
2026-09-22: **c01 and c04 hold one; c02, c03 and c05 do not.**

Dirty groups CANNOT be deleted (HTTP 405, no cancel verb). The two
routes are (a) ask the Dev Center service owners to expire them, or
(b) delete the box, which takes its history with it.
