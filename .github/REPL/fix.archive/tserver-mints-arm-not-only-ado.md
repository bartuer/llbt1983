# The token server mints ARM too — the scope was the only ADO-specific part

**MEASURED 2026-09-24.** User: *"tserver should work"*. It does, and the
consequence is larger than one query: **a container with no `az` login
can reach ARM.**

## The dead end this removes

`fleet.py` mints its ARM token by running `az account get-access-token`
**on the Windows tier over the `host` ssh alias** (`fetch_token()` →
`host_sh()`). That route has three ways to fail, and this estate hits
all three:

```
fleet: no ARM token.  ssh to 'host' answered but did not run a shell.
```

- `host` is not defined in this driver's `~/.ssh/config` at all;
- `az` on this box's Windows tier is **not logged in**
  (`ERROR: Please run 'az login'`);
- so every `fleet.py` verb that needs ARM — `ls` power state, `live`,
  `pools`, `projects`, `quota` — is unavailable here.

That was read as *"ARM is unreachable from this container"* and recorded
as such in plan 26's `26-I1`. **It was a statement about `az`, not about
the network.**

## What actually works

`bin/ado-token.mjs` mints through the **WAM broker** — Windows
`node.exe` + a bootstrapped MSAL runtime, no `az`, no ssh hop. It is
already running as `fleet-token.service` on :11435 on every provisioned
box.

Everything in it is generic except **one constant**:

```js
const ADO_SCOPE = "499b84ac-1321-427f-aa17-267ca6975798/.default";
```

Point that at ARM and the *same account* mints an ARM token:

```
default   aud=499b84ac-1321-427f-aa17-267ca6975798  scp=user_impersonation
override  aud=https://management.azure.com          upn=bazhou@microsoft.com
```

And ARM Resource Graph answers from the container that supposedly could
not reach it:

```
rows=3   BasicDevBox · InsightsServicesDev · OfficeAIPlatform
```

## The change

`ADO_SCOPE` now reads `ADO_TOKEN_SCOPE` from the environment, defaulting
to the ADO resource exactly as before:

```js
const ADO_SCOPE = process.env.ADO_TOKEN_SCOPE ||
  "499b84ac-1321-427f-aa17-267ca6975798/.default";
```

Verified both directions on the **installed** copy, not just the repo
one:

| call | aud |
|---|---|
| `node ado-token.mjs --decode` | `499b84ac-…` (unchanged) |
| `ADO_TOKEN_SCOPE=https://management.azure.com/.default … --decode` | `https://management.azure.com` |
| `fleet-token.sh ado` (live service) | 2471 chars, still fine |

Minimal and reversible: one env override, same default, no new endpoint.

## :trap: A 403 WITH A GOOD TOKEN IS A PERMISSION ANSWER

The reason this was chased at all was to resolve devbox **names**
(plan 26 `26-I1`). ARM got us in; the names did not follow:

```
projects/ODSP/users/me/devboxes             -> HTTP 403
projects/OfficeAIPlatform/…/devboxes        -> HTTP 403
projects/Sydney/…/devboxes                  -> HTTP 403
```

…with a **valid** `https://devcenter.azure.com/.default` token from the
same broker. And the control plane does not carry them either:
`microsoft.devcenter/projects/devboxes` returns **0 rows** in Resource
Graph — devboxes are a dataplane-only resource.

Both tokens were **decoded before anything was blamed**:

```
ADO   aud=499b84ac-…                  scp=user_impersonation
ARM   aud=https://management.azure.com upn=bazhou@microsoft.com
```

Without that step the obvious next move is a token rabbit hole — new
scopes, new client ids, re-bootstrapping the broker — and none of it
would have helped. The identity authenticates fine and is **not
authorized** on those projects. Closing it needs an RBAC grant
(DevCenter Dev Box User / Project Reader), not code.

## The generalisable rule

Three layers were confused with each other here, and each has a
different fix:

| layer | symptom | fix |
|---|---|---|
| **transport** | `ssh to 'host' … did not run a shell` | define the alias / use a different minter |
| **authentication** | no token, or wrong `aud` | scope or broker |
| **authorization** | valid token, HTTP 403 | RBAC grant |

`fleet.py`'s error text names only the first, which is why the second
and third went unexamined for a day. **Decode the token before blaming
the token, and name which of the three layers you are actually in.**

## Follow-up worth doing (not done here)

`fleet.py` could mint via the token server when `host`/`az` is
unavailable — the minter is already present on every box that runs the
service. That would make `fleet ls` report real power state from any
box instead of `power unavailable (dataplane)`. Left out on purpose:
this note's change is one line and reversible; rewiring `fleet.py`'s
token path is a separate, larger edit.
