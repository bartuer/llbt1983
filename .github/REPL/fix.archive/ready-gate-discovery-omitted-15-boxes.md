# The ready-gates swept 16 boxes and reported success on a 31-box fleet

**MEASURED 2026-09-23** (plan 25 item 2.3). All three stage gates —
`box-ready.sh:57`, `service-ready.sh:248`, `harness-ready.sh:70` —
carried the identical box-discovery line:

```bash
mapfile -t boxes < <(rg -o '^Host (c[0-9]{2})win' -r '$1' ~/.ssh/config | sort -u)
```

A bare sweep (no arguments) therefore graded **16 of 31 boxes**, printed
green rows, and exited 0.

## What it missed, and why each was invisible

| missed | count | why the regex could not see it |
|---|---|---|
| `ci01`–`ci14` (centralindia) | **14** | stem is `ci`, not `c` |
| `cj00` (japaneast) | **1** | stem is `cj`, *and* see the alias trap below |

**15 boxes, just under half the fleet**, in a command whose output reads
as a fleet verdict.

## Why this is the R-FLEET failure in its worst form

R-FLEET exists because a summed verdict hides a broken box. This is
worse than a wrong sum: the omitted boxes produce **no row at all**, so
there is nothing to notice. The sweep does not say "15 unknown" — it
says nothing, and exits 0.

> **A count of 16 green rows is not evidence about a 31-box fleet. It is
> evidence about 16 boxes, and silence about the rest.**

The symptom scales the wrong way, too: every box added outside the `cNN`
shape widens the blind spot while the output looks unchanged.

## The `win` tier was the wrong key from the start

`cNNwin` meant *"ssh to Windows sshd as `nx`, over the relay"*. Plan 23
deletes all three of those things, so **a relay-free box has no `cNNwin`
alias by design** (R-NORELAY). Discovery was keyed on the one tier the
estate is actively removing; `C00` and `cj00` were born without it.

The `wsl` alias is the tier that survives, so it is the honest key.

## :trap: THE FIRST FIX WAS WRONG AND LOOKED RIGHT

Widening the stem only:

```bash
rg -o '^Host ([a-z]+[0-9]{2})wsl' -r '$1' ~/.ssh/config     # 30 boxes
```

went from 16 → **30** boxes, picking up all 14 `ci*`. That jump made it
look like a fix. **cj00 was still missing**, because:

```sshconfig
Host cj00 CJ00 cj00wsl
```

declares three aliases on one line and `^Host (...)wsl` only ever reads
the **first token**. A partial fix that recovers 14 of 15 cases is the
hardest kind to catch — the number moved a lot, in the right direction,
and was still wrong.

**Verify a discovery fix by naming the box you know was missing, not by
watching the count rise.**

## The fix

Scan every token on every `Host` line:

```bash
mapfile -t boxes < <(rg -o '^Host .*' ~/.ssh/config 2>/dev/null \
    | tr ' ' '\n' | rg -o '^([a-z]+[0-9]{2})wsl$' -r '$1' | sort -u)
```

Applied identically to all three gates. Result: **31 boxes, cj00
included.** Explicit-argument mode is unchanged — it never went through
discovery, which is why `service-ready.sh cj00` had worked all along and
the gap stayed hidden.

## The general lesson

**A filter that selects the population is part of the result, and it is
never printed.** This is the same shape as the scan-range error recorded
the same day in plan 25 item 2.2: a `:2200` sweep of six addresses around
cj00 concluded "cj00 is the only live box in japan east" with a correct
positive control, and a full /17 sweep found twelve. In both cases the
*method* was sound and the *scope* was silently narrow.

Pair every sweep verdict with the population it actually covered:

    swept 31 of 31 boxes in ~/.ssh/config     <- say this
    16 boxes green                            <- not this alone
