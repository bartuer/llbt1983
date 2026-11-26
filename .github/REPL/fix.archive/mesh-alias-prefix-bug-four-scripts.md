# `m${name#c}wsl` — the same alias bug in four scripts, found one at a time

**2026-09-23.** Four independent scripts built a mesh alias by stripping
a literal `c` from the box name:

```bash
mesh="m${b#c}wsl"      # c02 -> m02wsl   ✅
                       # cj00  -> mj00wsl  (no such host)
                       # c5-72 -> m5-72wsl (ok)
                       # m01   -> mm01wsl  ❌ already m-keyed
```

The assumption is that every box is keyed `cNN`. It stopped being true
when the fleet grew `m`-keyed and address-keyed stems.

| # | script | call site | how it surfaced |
|---|---|---|---|
| 1 | `bin/fleet-fanout.sh` | push loop | a 661 MB payload silently never arrived; surfaced one step later as `UNPACK=failed` |
| 2 | `bin/fleet-mesh-keys.sh` | scp target + rendered alias | key copy mis-targeted; `c5-72` → `mm5-72wsl` |
| 3 | `bin/mesh-verify.sh` | `srcalias` / `dstalias` | found by grep, before it bit |
| 4 | `bin/service-provision.sh` | mesh-vs-relay choice | **never surfaced at all** — see below |

## The fix

```bash
mstem() { local b="${1#[cm]}"; printf 'm%swsl' "$b"; }
```

`${1#[cm]}` strips **either** prefix. `fleet-mesh-keys.sh:138` builds a
`*win` alias instead, so `mstem()` cannot be reused there — it needs
`m${name#[cm]}win`, which is why that line survived the first two fixes.

## :trap: A HALF-APPLIED FIX MOVES THE LIE

`fleet-fanout.sh` had `mstem()` defined and used it in the **push** loop
— but its **verify** loop still read `m${b#c}wsl`. So on an `m`-keyed
box the transfer succeeded and the verify dialled a nonexistent host,
got nothing, and printed:

```
  c5-72 MISMATCH:none
```

which reads as *"the copy failed"* when the copy had worked. Before the
partial fix the transfer lied; after it, the **check** lied. That is
worse: a broken check erodes trust in every green it ever printed.

**When fixing a pattern bug, grep for the pattern — do not trust that
the last person who touched the file finished the job.** All four of
these were found by `grep -rn 'm\${[a-z_]*#c}'`, not by testing.

## :trap: #4 FAILED SOFTLY, WHICH IS WHY IT LIVED LONGEST

`service-provision.sh` picks a transport:

```bash
mesh="m${b#c}wsl"          # bulk over the mesh
rel="${b}wsl"              # control path
tgt="$mesh"
if ! ssh "$mesh" true; then tgt="$rel"; fi     # silent fallback
```

A bad mesh alias just fails the probe and falls through to `rel`. The
box still provisions — over the slower path, with **no error and no
mention in the output**.

MEASURED: every `service-provision.sh cj00` run in plan 25 used the
fallback, because `cj00` → `j00` → `mj00wsl` does not exist. Every run
printed `reach via cj00wsl` and rc=0. Nothing was wrong enough to
notice.

> **A soft failure that degrades performance is harder to find than a
> hard one that stops the job.** The hard version (#1) was found in
> hours because a payload went missing; the soft version (#4) survived
> an entire plan execution and was only found by grepping for its
> siblings.

## Rule

- Build mesh aliases with `mstem()`, never inline.
- When one instance of a pattern bug is found, **grep for the pattern
  across `bin/` and `.github/skills/` in the same commit**. Two of these
  four were found that way; assume a fifth until the grep is clean.
- Check every call site in a file, not just the one that failed.

Clean as of 2026-09-23:

```bash
grep -rn 'm\${[a-z_]*#c}' bin/ .github/skills/*/*.sh   # -> no hits
```
