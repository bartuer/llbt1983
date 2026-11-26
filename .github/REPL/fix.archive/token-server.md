# The fleet token server — one primitive, every tier

MEASURED 2026-09-17 across c01–c05 plus the c02 container.

`bin/fleet-token-server.mjs` is a ~100-line HTTP front door for Azure
DevOps tokens, so **every tier fetches a credential the same way: one
GET, no secret required to ask.**

```
GET /health                -> {"status":"ok","port":11435}
GET /token/ado             -> {"access_token":"…","token_type":"Bearer"}
GET /token/ado?decode=1    -> the claims, WITHOUT the token (debug)
```

## The shape of the thing

```
        ┌──────────── WSL distro (owns the broker identity) ────────────┐
        │  fleet-token-server.mjs  :11435  bind 0.0.0.0                 │
        │      └── ado-token.mjs ── Windows WAM broker (~8 s cold)      │
        └───────────────────────────────────────────────────────────────┘
             ▲                                    ▲
  127.0.0.1:11435                    host.docker.internal:11435
             │                                    │  (172.17.0.1)
     distro consumers                      container consumers
```

`bin/fleet-token.sh` is the single client. It probes both base URLs and
uses whichever answers, so **the caller never picks a tier.**

## Why HTTP and not the ssh hop it replaced

The first cut reached the minter over ssh, which meant mounting an ssh
**private key** into the container. That is strictly worse than the thing
being protected:

| secret | blast radius | lifetime |
|---|---|---|
| ssh private key | shell access to the WSL box | durable |
| ADO token | one scoped API credential | ~1 hour |

Trading a large durable secret for a small ephemeral one is backwards.
Over HTTP **the container presents NOTHING** — it just asks — and the
broker identity never leaves the box that owns it.

## The cache is the feature — MEASURED 800x

The minter shells out to Windows and takes seconds. Every `git fetch`
would pay that without a cache:

```
call1  7.99s     <- cold: WAM broker round trip
call2  0.01s     <- warm
call3  0.01s     <- warm
```

Cached in **memory only**, until shortly before the JWT's own expiry.
Nothing is written to disk: a dotfile secret outlives the secret.

Token shape, measured (`--decode`, which never prints the value):

```
aud   499b84ac-1321-427f-aa17-267ca6975798   (Azure DevOps)
appid 04b07795-8ddb-461a-bbee-02f9e1bf7b46
upn   bazhou@microsoft.com
scp   user_impersonation
len   2403        <- an Entra JWT, NOT a 52-char PAT
```

:trap: **LENGTH IS NOT A CONSTANT — do not assert it.** `bin/npm-auth.sh:11`
records `2672 chars` from an earlier measurement; today the same call returns
**2403** on both tiers. An Entra JWT's size varies with its claims, so a test
that pins a number will go red for no reason. What IS load-bearing is the
SAME-WINDOW EQUALITY: distro 2403 == container 2403 in the same minute proves
both tiers reached ONE minter. Assert `length > 1000` (i.e. a JWT, not a
52-char PAT) and assert the two tiers AGREE — never the literal value.

## Fleet state

```
BOX  P11435  BIND           HEALTH  ACTIVE  ENABLED  RESTART  NRESTARTS
c01  LISTEN  0.0.0.0:11435  200     active  enabled  always   0
c02  LISTEN  0.0.0.0:11435  200     active  enabled  always   0
c03  LISTEN  0.0.0.0:11435  200     active  enabled  always   0
c04  LISTEN  0.0.0.0:11435  200     active  enabled  always   0
c05  LISTEN  0.0.0.0:11435  200     active  enabled  always   0
```

Unit is `fleet-token.service`, `ExecStart=/opt/fleet-token/bin/fleet-token-server.mjs`,
`Restart=always`, **active AND enabled 5/5** — so it is armed now and
survives a reboot (the `is-active` vs `is-enabled` gap that bites
elsewhere in this repo is closed here).

Container reachability verified from c02's `officeagent-dev`:
`host.docker.internal` -> `172.17.0.1`, `/health` ok, `/token/ado` -> **200**.

## Traps, each paid for

:trap: **BIND 0.0.0.0, NOT 127.0.0.1.** A container reaches its host over
the docker gateway (172.17.0.1); a loopback-only listener is invisible to
exactly the caller this server exists for.

:trap: **THE UNIT IS `fleet-token.service`, NOT `fleet-token-server`.**
Probing the wrong name returns `inactive` / `not-found` on 5/5 — a clean,
uniform, entirely false "nothing supervises this". Measured this session:
the false table said `inactive not-found` while the real unit was
`active enabled` on every box. Confirm with the cgroup:
`cat /proc/<pid>/cgroup` -> `0::/system.slice/fleet-token.service`.

:trap: **DO NOT FOLD THIS INTO L-SERVER.** User ruling 2026-09-17: *"do
not change lserver, for token purpose"*. L-server (:11434) is the live
model proxy; editing it broke the service once and was reverted. Separate
process, separate port, separate lifecycle — 11435 sits next to 11434 only
so the convention reads obviously. **Zero shared code.**

:trap: **DO NOT LOG THE TOKEN.** Every path logs a verdict and a LENGTH,
never the value.

## npm and pip do NOT talk to the token server — and cannot

This is the part most likely to be misremembered. Only **git** has a live
path, because a credential *helper* is a hook git invokes per request:

```
git   ──► credential.helper = git-credential-fleet ──► fleet-token.sh ──► :11435   LIVE
npm   ──► ~/.npmrc  _password=<base64>                                            SNAPSHOT
pip   ──► pip.conf  index-url=https://<token>@…                                    SNAPSHOT
```

`npm-auth.sh` and `ado-auth.sh` call the primitive **once** and copy the
result into static config files. Consequences that follow from that, all
measured previously and re-confirmed by the file contents on c02:

- **The ADO JWT is short-lived** (well under a day). A box that worked
  this morning fails this afternoon with an error that reads like a broken
  setup. Re-run the script; it is cheap.
- **npm wants `_password` BASE64-encoded**; git and pip take the token
  RAW. A raw token in `_password` authenticates as garbage and returns
  401, which reads like a bad credential.
- **TWO `.npmrc` files, and the repo-local one WINS.** npm and the yarn
  ado-auth plugin read `<repo>/.npmrc` before `~/.npmrc`. Measured: home
  token md5 `0348b07f` vs repo `c5485381` — `npm view` failed with "npm
  login" while the fresh token returned 200 from the same host seconds
  earlier. Refreshing only one leaves a stale credential winning.

A registry proxy or a helper-shaped hook for npm/pip would close the gap;
neither exists today.

## Git identity and the helper are NOT uniform across tiers

MEASURED 2026-09-17 — three tiers, three different answers:

```
tier                helper                              user.name     user.email
distro (cNNwsl)     git-credential-fleet   5/5          NONE 5/5      NONE 5/5
human  (cNNu)       GCM (git-credential-manager.exe)    Bartuer Zhou  bazhou@microsoft.com
container (cNN)     (none)                              NONE          NONE
```

Two real gaps:

1. **No `user.name` / `user.email` on the distro tier, 5/5.** A commit
   made as root on a fleet box is authored by `root@CPC-bazho-XXXXX`.
   That already happened: `3a16d97c67` in OfficeAgent is authored
   `root@CPC-bazho-PMBMN.localdomain`.
2. **The container is configured for nothing**, despite being *able* to
   do it: `/workspace/cluster/bin/git-credential-fleet` is present on the
   shared mount, `fleet-token.sh` is present, and
   `host.docker.internal:11435/token/ado` returns **200** from inside.
   Only the `git config` lines are missing.

Tracked as plan 07 Phase 6.

## CORRECTION 2026-09-18 — the helper was NOT wired, and had regressed

The table above records `git-credential-fleet 5/5` on the distro tier.
**Re-measured today it was `git-credential-manager.exe` on 5/5** — the
Windows GCM, i.e. the exact standing hang trap `bin/gcm-hang-fix.sh`
exists to defuse. Something re-provisioned it back.

How it surfaced is the part worth keeping, because none of it looked
like a credential problem:

| symptom | what it looked like | what it was |
|---|---|---|
| `git fetch` returned `Already up to date` on a stale ref | box genuinely current | the fetch before it had FAILED; merge was truthful about a ref nothing updated |
| `git ls-remote` printed nothing, no error | remote has no refs | `RC=124` — a TIMEOUT, invisible because `$?` was never captured |
| `disperse` printed no row at all for c04 | ssh down | ssh answered in <1s; the remote GIT COMMAND blocked on GCM's prompt |
| `disperse` said `DIVERGED` | box has local commits — reduce it | box had ZERO commits; it simply lacked the tip OBJECT |

**`ConnectTimeout` does not cover this class at all** — the connection
succeeds and the *command* stalls, so every guard aimed at the network
misses it. A hard `timeout` on the remote command plus
`GIT_TERMINAL_PROMPT=0` is what bounds it.

Fixed in two halves (R-REPEATABLE):

```bash
# 1. defuse the trap  -> fails FAST instead of hanging
printf '%s\n' c01wsl c02wsl c03wsl c04wsl \
  | xargs -P8 -I{} ssh {} 'bash -s apply' < bin/gcm-hang-fix.sh

# 2. wire the replacement -> actually authenticates
git config --global --unset-all credential.helper
git config --global credential.helper /workspace/cluster/bin/git-credential-fleet
```

Step 1 alone is NOT the fix, and the intermediate state proves why: with
the helper merely cleared, c04 returned `could not read Username ...:
terminal prompts disabled` — fast, honest, and still unable to fetch.
**`fleet-token.service` was `active` on 4/4 the whole time.** A running
primitive that nothing is configured to call is indistinguishable from an
absent one, which is why "is the service up" was the wrong question.

MEASURED after both halves: c04 fast-forwarded with no token workaround,
and a re-run is a clean `AT-TIP` on 4/4.
