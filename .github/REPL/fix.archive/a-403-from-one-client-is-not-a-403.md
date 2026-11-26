# A 403 from one client is not a 403 from the service

**MEASURED 2026-09-24.** I concluded the DevCenter dataplane refused our
identity, wrote that into a plan as an RBAC gap, and was wrong. The
service was fine. The client was mine.

## The wrong conclusion, and why it felt sound

Trying to map three boxes to their real names, I called the dataplane
directly:

```
GET /projects/ODSP/users/me/devboxes             -> HTTP 403
GET /projects/OfficeAIPlatform/…/devboxes        -> HTTP 403
GET /projects/Sydney/…/devboxes                  -> HTTP 403
```

I did the careful thing first — **decoded both tokens** before blaming
anything:

```
ADO  aud=499b84ac-…                    scp=user_impersonation
ARM  aud=https://management.azure.com  upn=bazhou@microsoft.com
```

Valid tokens, right audience, right user. So: *authenticates fine, not
authorized.* I even named the fix — "needs DevCenter Dev Box User on
those projects" — and recorded it as outside the plan's scope.

Every step was sound. The chain was still wrong, because **it never
varied the client.**

## What settled it

The user said: *"check helix, fleet.py works there"*.

```
$ ssh helix 'cd …/cluster && python3 bin/fleet.py live'
{"box": "C00", "power": "Running", "project": "ODSP", …}
{"box": "C01", …}
… 31 boxes, all Running
```

`fleet.py` does not use raw REST. It shells out to
**`az devcenter dev dev-box list --endpoint …`**. Same identity, same
endpoint, same projects — and the full list comes back.

So the 403 was a property of *how I asked*, not *whether I was allowed*.

:hard-rule: **BEFORE CONCLUDING "NOT AUTHORIZED", RUN THE TOOL THAT
ALREADY WORKS.** Decoding the token proves the token. It says nothing
about the client, the API version, or the path. Varying the client is
one command and it outranks any amount of reasoning about claims.

## The second bug, which is why this took two passes

`fleet.py live` had been *failing silently on helix too* — rc=1, no
output — so my first check ("does fleet.py work there?") appeared to
confirm the dataplane was unreachable from everywhere.

Root cause: `fetch_token()` mints ARM by running `az` **over the `host`
ssh alias**. On helix that alias resolved to:

```
Host helixwsl host
     Hostname 127.0.0.1
     Port 2200
     ProxyJump helixwin      <-- helixwin = 127.0.0.1:2323
```

`helixwin` is the **relay tunnel plan 23 removed**. The jump host was
gone, so `ssh host` hung to a banner timeout, so no token, so
`fleet.py live` died quietly and `ls` printed the reassuring
`power unavailable (dataplane) — showing inventory only`.

Fixed by pointing the alias at the forward helix actually publishes —
`127.0.0.1:23023` via `ProxyJump sea`:

```
ssh host                -> CPC-bazho-DOABL
fleet.py token --force  -> token cached at /tmp/.fleet-armtok
fleet.py live           -> 31 boxes, all Running
```

:trap: **A DEAD `ProxyJump` DOES NOT FAIL FAST.** It hangs to a timeout,
and every caller inherits the hang as a *silent* failure. The error text
`fleet.py` prints for this — "ssh to 'host' answered but did not run a
shell" — names the transport but not the reason, so the natural reading
is "the host is broken" rather than "the jump host was retired".

## What the authority actually says

```
C00..C17    18 boxes   ODSP · OfficeAIPlatform · Sydney   all Running
CJ0..CJ11   12 boxes   japaneast                          all Running
helix                  eastasia
```

**31 boxes, every one Running.** A plan of mine had recorded eight of
them as "NOT-YET-CREATED", inferred from ARM showing `ip=-` plus a
subnet scan finding nothing.

:trap: **"NOT REACHABLE FROM HERE" IS NOT "DOES NOT EXIST".** Two
probes, both accurate about reachability, generalised into a claim about
existence — and the one tool that could have contradicted it was broken
in a way that produced no error.

## What is still genuinely unknown

The names still cannot be assigned to the three unmapped boxes, but for
a *different* reason than I recorded, and this one is measured with a
control (m00 **is** C00):

| identifier | value for C00 / m00 |
|---|---|
| dataplane `uniqueId` | `4687e071-3d1a-43cf-8ebe-5ae64752d74d` |
| IMDS `compute.name` on the box | `CPC_f781d145-772f-4c85-82d3-4859b313a07d` |
| `show-remote-connection` `cpcid` | `8ab8c7db-6545-496a-92c2-085e9bf7dcc6` |

**Three different GUIDs for one machine**, and the box cannot
self-report any of them: `HKLM\…\Windows365` holds only `PartnerId` and
`LicenseBusinessType`, and the dataplane detail carries no hostname
(grepping the full `dev-box show` JSON for `CPC-bazho-OUQ6D` returns
nothing).

So the join has no key — which is why the three unknown boxes' IMDS
GUIDs match nothing in the 30-row `uniqueId` list. That is now an
*understood* gap rather than a guess.

Untried routes that would close it: the Windows-365 `cloudPCs` Graph API
(`cpcid` is its key), or powering boxes off one at a time and watching
which address goes dark — crude, decisive, needs no new permission.

## The shape to remember

| I concluded | actually |
|---|---|
| service refuses us (403) | *my client* got 403; `az` got the full list |
| dataplane unreachable from the estate | reachable; the token path was broken |
| 8 boxes were never created | all 31 exist and run |
| IMDS GUID identifies the devbox | it is a third, unrelated namespace |

Four wrong conclusions, each drawn from a correct measurement. The
common defect is the same every time: **a probe's result was reported as
a property of the world instead of a property of the probe.**


---

## CORRECTED 2026-09-24 (same day): the cause was NETWORK EGRESS

This note's headline rule is still right — *vary the client* — and it is
what got the box list out of the dataplane. But the **cause** it settles
on ("a property of how I asked") is wrong, and the correction matters
because it changes what you would go and fix.

The missing control was varying the **host**, not the client:

```
c00 broker devcenter token, sent FROM c00    -> 403
helix `az`  devcenter token, sent FROM c00    -> 403
c00 broker devcenter token, sent FROM helix   -> 200
```

`az` appeared to be the magic ingredient only because every successful
call happened to run **on helix**. The two calls differed in two ways at
once — client *and* host — and I attributed the difference to the one I
had been looking at.

So:

- **`az login` on c00 would not help.** Nothing configurable on c00 does.
- **helix is the only egress** that reaches the DevCenter dataplane.
- The composable pattern: mint the token anywhere (the WAM broker on c00
  is fine), **send it from helix**.

Full write-up, including the contrast with a *real* authorization
boundary (Graph `cloudPCs`, where two clients on one box agree on 403):
`fix.archive/the-403-was-network-egress-not-identity.md`.

:trap: **A CORRECT RULE CAN CARRY A WRONG CAUSE.** "Vary the client"
fixed the immediate problem and hid the real variable for another
session. When a rule works, check whether it worked *for the reason you
think* — otherwise the next failure of the same shape gets the same
wrong diagnosis.
