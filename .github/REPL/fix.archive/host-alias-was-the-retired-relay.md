# `ssh host` was still the retired relay — and that is why box names got invented

**MEASURED 2026-09-24 on cj00 (`CPC-bazho-P6KXE`, 10.12.0.153).**

The user's report: *"it is push from c00wsl, it failed get all box and
begin invent box name by ip"*. Both halves are accurate, and they are
the same bug four layers apart.

## The chain, measured end to end

```
bin/ssh-host-alias-fix.sh  writes  Host helixwsl host -> ProxyJump helixwin
                                   Host helixwin      -> ProxyJump sv   (user nx, :2323)
`sv` is not defined anywhere       (plan 23 retired the relay; `fleet.py
                                    sshconfig` emits a relay-free config)
    -> ssh host            hangs, then "Could not resolve hostname sv"
    -> fetch_token()       returns "" (it runs `az` through `ssh host`)
    -> fleet.py ls         "power unavailable (dataplane)" · 0 Running
    -> the estate has no authority for box NAMES
    -> names get derived from ADDRESSES: c5-72, c5-73, c5-75
```

Measured before the fix:

```
$ ssh -G host | grep -E 'hostname|port|proxyjump'
hostname 127.0.0.1   port 2200   proxyjump helixwin      <- the relay route
$ grep -c '^Host sv' ~/.ssh/config
0                                                        <- dangling
$ python3 bin/fleet.py ls | tail -2
31 boxes | 0 Running | 6 IPs known
power unavailable (dataplane) — showing inventory only
```

After:

```
$ ssh -G host | grep -E 'hostname|port|proxyjump'
hostname 127.0.0.1   port 23023   proxyjump sea
$ ssh host hostname
CPC-bazho-DOABL
$ python3 bin/fleet.py live | wc -l
31                        # C00-C17, CJ0-CJ11, helix — ALL Running
```

**The real names are `CJ0`…`CJ11`.** `c5-72` / `c5-73` / `c5-75` in
`bin/fleet-ips.json` are address-derived placeholders for boxes that
have had proper names all along; the tool simply could not read them.

## The three defects in one script

`bin/ssh-host-alias-fix.sh` is the fixer that owns the `host` alias.

1. **It graded PRESENCE, not the ROUTE.** `has_alias host` returns true
   for a block pointing at a jump host that does not exist, so the
   script printed `UNCHANGED (helixwin+host already present)` and
   `exit 0` for a completely dead route. Its own step 4 already knew
   better ("VERIFY THE ROUTE, not the file") — step 1 never asked.

2. **It re-added the banned relay.** When `helixwin` was missing it
   *appended* it: `User nx`, port 2323, `ProxyJump sv` — a shared local
   admin over the retired relay, which R-NORELAY bans outright. A fixer
   that reinstalls what plan 23 removed is the "every step back to the
   relay is individually reasonable" trap, shipped as a script.

3. **Its verifier read the wrong file.** Both dials in step 4 omitted
   `-F "$CFG"`, so with `SSH_CONFIG` set they graded `~/.ssh/config`
   instead of the file just edited. MEASURED: an edited fixture whose
   route resolved to `port 23023` was reported as
   `proxyjump=helixwin ... Connection closed` — the *unedited* config's
   route. A verifier pointed at the wrong file manufactures both false
   greens and false reds.

## What the fix does

- `route_is_stale()` asks **ssh**, not grep (ssh merges per keyword
  across blocks; only it knows what resolved). Stale = proxyjump is
  `helixwin`, or `sv` is in the chain but undefined.
- A stale route is **commented out, not appended past** — first-match-wins
  is what makes appending safe for an *absent* alias and useless for a
  *wrong* one. The old lines are preserved with a `# RETIRED by …` prefix.
- `helixwin` is no longer a thing this script adds, at all.
- It **refuses** to write a `ProxyJump sea` when no `sea` block exists,
  rather than creating the same dangling reference one name along. That
  is the bug it used to ship: its header said "add the jump host first"
  while it wrote a pointer to an unresolvable one.

## Fixture matrix (all four cases, before any live box was touched)

| fixture | state | verdict |
|---|---|---|
| A | stale relay route, `sea` present | `WOULD_ADD host(stale-relay-route)` |
| B | stale route, **no** `sea` | `FAIL` rc=2 — refuses to dangle |
| C | correct `sea` route already | `UNCHANGED` rc=0 |
| D | no `host` alias, `sea` present | `WOULD_ADD host` |

Case A is the regression test: it is byte-for-byte the shape that
returned a green `UNCHANGED` before. Runs 2 and 3 on a repaired config
both report `UNCHANGED` — idempotent.

## The shape to remember

:hard-rule: **AN ALIAS THAT RESOLVES IS NOT A ROUTE THAT WORKS.**
`grep`, `has_alias`, and `ssh -G` all succeed on a config whose jump
host does not exist. Only a **dial** distinguishes them, and a fixer
that returns `UNCHANGED` without dialling is asserting something it
never tested.

:trap: **A DEAD `ProxyJump` DOES NOT FAIL FAST** (already recorded in
`a-403-from-one-client-is-not-a-403.md`, and this is the second time it
has bitten). It hangs to a timeout, so every caller inherits it as a
*silent* failure — which is why this surfaced as "invented box names"
rather than as "ssh is broken".

:trap: **WHEN THE AUTHORITY IS UNREACHABLE, TOOLS DERIVE.** `fleet.py`
degraded politely — inventory-only, addresses for names — and every
individual step was defensible. The estate then accumulated
address-shaped names in a committed file. Grade the AUTHORITY's
reachability explicitly; a tool that silently substitutes a weaker
source is how a placeholder becomes a permanent name.

(link "bin/ssh-host-alias-fix.sh" 1)
(link ".github/REPL/fix.archive/a-403-from-one-client-is-not-a-403.md" 1)
(link ".github/REPL/fix.archive/sea-jump-client-config.md" 1)
