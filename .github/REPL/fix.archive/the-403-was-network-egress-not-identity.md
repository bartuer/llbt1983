# The 403 named the caller's LOCATION, not the caller

**MEASURED 2026-09-24.** One HTTP 403, three wrong diagnoses across two
sessions, and the control that settles it is a single command.

## The question that forced it

> *"do we need an az login on c00wsl windows side to resolve the fleet.py
> devcenter token? or you already resolve it? helix have access, right?"*

Reasonable, and the answer is **no** — `az login` on c00 would not have
helped at all. Proving that took the one experiment nobody had run.

## The control

Same URL, same api-version. One token, sent from two boxes:

```
c00 broker devcenter token, sent FROM c00     -> 403
helix `az`  devcenter token, sent FROM c00     -> 403
c00 broker devcenter token, sent FROM helix    -> 200   <-- !
```

**c00's own token works — from helix.** The token is fine. The identity
is fine. The permission is fine. What differs is *where the packet
leaves from*.

:hard-rule: **WHEN A CALL FAILS, VARY EXACTLY ONE THING AT A TIME —
AND MAKE SURE "WHERE IT RAN" IS ON THE LIST.** Token, client, URL and
api-version were all varied over two sessions. Location was not, because
it does not look like a variable.

## The three wrong diagnoses, in order

Each was tested, each felt rigorous, each was wrong:

| # | hypothesis | how it was tested | why it was wrong |
|---|---|---|---|
| 1 | the token is bad | decoded it — `aud`, `upn`, `scp` all correct | token was never the issue |
| 2 | identity lacks RBAC | "valid token + 403 = not authorized" | no grant was needed |
| 3 | the client's request shape | `az` worked where raw REST 403'd → "az sends something special" | `az` works *from helix*; raw REST also works from helix |

Diagnosis 3 is the instructive one. It produced a **true observation**
(`az` succeeded, my REST call failed) and a **false cause**, because the
two calls differed in *two* ways at once — client **and** host. Fixing
the client was the obvious move and would have failed forever.

The `--debug` trace even confirmed there was nothing special about the
client: same scope (`https://devcenter.azure.com/.default`), ordinary
headers (`Accept`, `x-ms-client-request-id`, `User-Agent`), and the path
`/devboxes?api-version=2025-08-01-preview`. Copying all of it into a
raw call from c00 still returned 403.

## What this means operationally

**helix is the only route to the DevCenter dataplane, and nothing on
c00 can change that.** Not `az login`, not a new scope, not an RBAC
grant. The useful consequences:

- `fleet.py live` must run **on helix** (as the user said at the outset).
- Any devbox dataplane query can be *composed* across boxes: mint the
  token anywhere (the WAM broker on c00 works fine), **send it from
  helix**. The cross-test above is exactly that pattern, and it returned
  200.

## A related route that IS a permission problem

For contrast, because the two look identical from one call — the
Windows-365 Graph `cloudPCs` API:

```
raw REST from helix  -> 403
az rest  from helix  -> Forbidden({"code":"accessDenied"})
```

**Two different clients, same box, same answer.** That is what a real
authorization boundary looks like: varying the client changes nothing.
The devcenter 403 failed that test — `curl` and `az` agreed *within* a
box and disagreed *between* boxes.

:trap: **"VALID TOKEN + 403 = NOT AUTHORIZED" IS NOT A THEOREM.** It is
one hypothesis among several, and it is the most expensive to act on
(it sends you to request permissions you already have). Rank it below
the two cheap controls: vary the client, vary the host.

## The unfinished business

The reason for all of this was mapping three boxes to their real names.
With a 200 in hand, the full per-devbox field set is:

```
actionState activeHoursConfiguration createdTime hardwareProfile
hibernateSupport imageReference lastConnectedTime localAdministrator
location name osType poolName powerState projectName provisioningState
singleSignOnStatus storageProfile uniqueId uri user
```

**No hostname. No IP. No MAC.** So the join key does not exist in this
API — the gap is now *confirmed* rather than merely unfound, which is a
better place to stop than where the last three attempts stopped.
