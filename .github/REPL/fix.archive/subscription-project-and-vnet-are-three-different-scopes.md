# "Sydney" names three different things, and only one of them is C16's

MEASURED 2026-09-25, chasing "is c16's emacs and ghcp ready?"

## The mistake

`bin/fleet.py`'s docstring records:

```
c04  az account get-access-token -> eyJ0eX...   (Sydney Evaluation Platform)
```

Read that, saw "Sydney", and concluded **c04 can reach C14-C16 because
they are the Sydney project**. Ran `fleet.py live` on c04 expecting the
Sydney boxes. Got `fleet: dataplane returned no boxes`.

## The measurement that kills it

Three identifiers, all containing or adjacent to the word "Sydney":

| thing | kind | id |
|---|---|---|
| `Sydney Evaluation Platform` | **subscription** (c04's login) | `8c752247-2040-4e31-b54f-f33aac2df3be` |
| `Sydney` | **Dev Center project** (C14-C16) | `49e40e7d-1dfb-4896-8fef-ccb02d3d3ce9` |
| `ODSP` | **Dev Center project** (C00-C08, C17) | `8a29c34d-3ee3-4224-aa7f-ebefca8e33ec` |

**c04's token subscription matches NEITHER project's subscription.**

:trap: **THE FAILURE WAS NOT AN AUTH ERROR, WHICH IS WHY IT MISLEADS.**
The token is VALID and mints fine. `fleet.py live` returned "dataplane
returned no boxes" -- an EMPTY RESULT, not a 401. An empty list reads as
"those boxes don't exist" or "the API is broken"; the real cause is that
the token scopes to a subscription holding none of them. `fleet.py`'s own
header already says it: **"NINE SUBSCRIPTIONS. Our 9 projects live in 9
different subscriptions."**

## The three independent scopes

A box is behind THREE separate walls, and they do not imply each other:

| axis | governs | C16 status from c00 |
|---|---|---|
| **subscription** | whether a TOKEN can see the box | no login held anywhere on this fleet |
| **project** | Dev Center membership, WinRM creds | `Sydney`, not `ODSP` |
| **VNet / proxy-ARP** | whether a PACKET can arrive | `No route to host` |

Crossing one buys nothing. With a perfect token the L2 partition still
blocks the dial; with perfect routing the control plane still returns
nothing. **C16 needs both, and this estate holds neither.**

## Why the control proves it is unanswerable rather than "not ready"

Probing `10.30.10.51` (c16) beside `10.30.10.99` (an address NOBODY
claims) from four observers:

```
OBSERVER  c16 10.30.10.51      CONTROL 10.30.10.99
c00       No route to host     No route to host
c01       No route to host     No route to host
c08       No route to host     No route to host
c17       No route to host     No route to host
helix     Connection timed out Connection timed out
```

Byte-identical. So "c16's emacs is not ready" is INDISTINGUISHABLE from
"that is the wrong address", "the box is deallocated", and "the gateway
declines to ARP for it". Reporting a red cell would point at the wrong
fix. The honest answer is *no probe available here can settle it*.

:trap: **THE ADDRESS ITSELF IS UNVERIFIED.** `10.30.10.51` for c16 came
from helix's `~/.ssh/config`, not from the box. c14/c15/c16 are the
hostnames recorded from that file and never confirmed against a live
`uname -n` -- unlike c00-c05/c07/c08/c17, which were verified 9/9.

## The rule

**Never infer a scope from a NAME.** The skill already records this for
box numbers ("C17 is ODSP" -- the project is not a numeric range). This
is the same error on a SUBSCRIPTION name, and it cost a wrong claim to
the user mid-session. Read the id, not the label:

```bash
# project -> subscription
fleet.py projects
# this host's token -> subscription
cmd.exe /c "az account show -o json"   # compare the "id", never the "name"
```

:trap: **`cmd.exe` / `powershell.exe` ARE NOT ON PATH OVER `ssh cNNwsl`.**
A bare `cmd.exe /c ...` returns `command not found`, which renders as an
empty cell and reads exactly like "not logged in". Use the absolute path
`/mnt/c/Windows/System32/cmd.exe` and `cd /mnt/c` first. This is the
second time this exact trap produced a wrong conclusion in one session
(the first: "bazhou has no admin rights").


## CORRECTION 2026-09-25 — THE ADDRESS WAS WRONG, AND THAT WAS THE WHOLE BLOCKER

Everything above about THREE SCOPES stands. But the concrete conclusion
drawn from it -- "no probe available here can settle c16" -- was WRONG,
and wrong for a reason worth keeping.

**c16 is `10.12.0.127` -- JAPANEAST, not `10.30.10.51`.** The registry
carried a southeastasia address for a japaneast box. Every probe in the
table above dialled an address c16 never had, from observers in the
wrong region, and the uniform `No route to host` looked like a firewall
verdict when it was a WRONG NUMBER.

A concurrent session measured it correctly and reached the box (commit
`ace79814`, plan 31 item 4.3), answering the question I had declared
unanswerable:

```
probe   c16      cj10 (reference)
git     yes      yes
rg      NO       yes
node    ABSENT   v24.21.0
emacs   ABSENT   GNU Emacs 30.1
bundle  NO       yes
```

c16 never ran ANY provisioning stage. It also corrected c14 to
`10.30.10.50` -- the value the USER gave earlier in that session and
which I had recorded as `.58` from helix's config.

:trap: **A KNOWN-EMPTY CONTROL PROVES THE PROBE CANNOT DISCRIMINATE --
IT DOES NOT PROVE THE TARGET IS UNREACHABLE.** The control in the table
above was sound and its conclusion ("these cells carry no information")
was correct. The error was the NEXT step: treating "this observer set
cannot distinguish" as "the box cannot be reached". A control bounds
what THIS measurement can say; it says nothing about a route that was
never tried, and it cannot detect that the ADDRESS ITSELF is wrong --
a wrong address and a filtered one are identical at layer 2.

:trap: **THE UNVERIFIED FIELD WAS FLAGGED AND STILL TRUSTED.** The note
above already said "the address itself is unverified -- it came from
helix's config, not from the box". That caveat was written, published,
and then reasoned past. **An unverified input invalidates every
conclusion downstream of it**, including a negative one; flagging it is
not the same as honouring it.

The three-scopes finding remains true and useful. It was simply not
what was blocking c16.
