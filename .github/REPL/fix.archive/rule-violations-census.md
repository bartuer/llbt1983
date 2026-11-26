# R-* rule violations — a census, not an impression

Mined 2026-09-16 from two corpora, because "there are one thousand dirty
and mess bug violate the hard rule anywhere" is a *feeling* and the repo
can answer it with a *number*.

    SOURCE  git log (548 commits, all branches) + this session's events.jsonl
    TERM    correction-class language, intersected with per-rule topic terms
    TASK    count per rule, and say what the counts mean

## Headline: 59 of 548 commits are corrections — **10.8%**

```
git log --all --pretty=%s | rg -ci 'wrong|revert|correct|disprove|mistake|
                                    broke|regress|undo|restore|stale|false'
  -> 59        of 548 total
```

Not a thousand. But one in nine commits exists to undo or correct an
earlier one, and that is the number worth acting on.

## Per rule — commits that are BOTH on-topic AND a correction

| rule | violations | what the violations look like |
|------|-----------:|-------------------------------|
| **R-WSLOWNER** | **15** | the nx-distro model, `.wslconfig` in the wrong profile, portproxy vs mirrored, `UbuntuFleet` |
| **R-MEASURE** | **15** | "false green", "my probe, not a fleet fault", "the recorded row is stale" |
| **R-ALIAS** | **8** | "the win tier measured WSL", "the manifest lands in the WRONG HKCU", "the wrong remote" |
| R-IDENTITY | 3 | S4U / Entra / credential-path corrections |
| R-FLEET | 3 | "service checkpoint was 4/4 green on a 4/4 broken fleet" |
| R-AWAIT | 1 | one race/timeout correction |
| R-REPEATABLE | 1 | a by-hand fix that had to be re-shipped as a script |

**Three rules carry 38 of 46 classified violations (83%).** They are also
the three with the most expensive failure mode, which is not a coincidence
— see below.

## This session alone: 61 of 193 user messages are corrections (31.6%)

Nearly a third of what the user typed was telling me I was wrong. By
topic (messages may touch several):

```
R-WSLOWNER  48    R-IDENTITY  36    R-ALIAS  33
R-FLEET     25    R-REPEATABLE 19   R-MEASURE  8
```

The session rate (31.6%) is **3× the all-time commit rate (10.8%)**. The
commit log under-reports, because a correction the user makes in
conversation only becomes a commit if I was already wrong *in a file*.

## The pattern: every top-3 rule fails the same way

Not by erroring. **By returning a confident, plausible, wrong answer.**

- **R-MEASURE** — `c96a884` "service checkpoint was 4/4 green on a 4/4
  broken fleet". Four boxes agreeing reads as corroboration; it was one
  broken probe, four times.
- **R-ALIAS** — `ddfd9c5` "the win tier measured WSL". `-t win os='uname -s'`
  returned **Linux on 4/4**, so a real fleet drift hid for a whole session
  behind a uniform column.
- **R-WSLOWNER** — an nx distro binds `0.0.0.0:2200` *inside itself* and
  answers its own loopback. Every layer measures healthy; the box is
  unreachable.

**Uniformity across a fleet is evidence about the PROBE at least as often
as about the fleet.** That single sentence would have prevented the
majority of the R-MEASURE and R-ALIAS entries above.

## Why the rules did not prevent this

Measured 2026-09-16: **9 hard rules, 1 runnable gate.** Rules are *cited*
in 9 scripts — but citation is not enforcement, and every violation above
passed review by a human (or a model) reading code and believing it.

The corrective is not more prose. It is that a rule without a check is a
suggestion:

```bash
bin/rules-audit.sh     # the five WSL rules, on the CODEBASE.  exit 0 = clean
bin/box-ready.sh       # bootstrap readiness, on the BOXES.    exit 0 = ready
```

Both are mutation-tested — injecting `wsl --import` into
`provision-human.ps1` flips RULE-1 to FAIL and removing it restores PASS,
so they discriminate rather than merely passing.

Writing `rules-audit.sh` immediately produced **three false verdicts of
its own**, each now a `:trap:` in its source, and each an R-MEASURE
violation in miniature:

1. a `#` filter does not strip PowerShell `<# … #>` headers — and every
   provisioner header *quotes* the verbs it refuses, so RULE-1 failed on
   documentation;
2. `awk`'s line number became a phantom "port 2201" — RULE-4 failed on
   line numbers, ports that exist nowhere in the file;
3. `fleet.py` *emits* ssh-config text, so dead port 2224 lives inside a
   quoted string that is documentation, not use.

**A false FAIL is worse than no audit**: it teaches the reader to ignore
the tool. All three were caught only by reading the `--verbose` output
instead of trusting the verdict — which is R-MEASURE applied to the
enforcement layer itself.

## What to do with this

1. **Gate the top 3 first.** R-WSLOWNER is now gated. R-MEASURE and
   R-ALIAS are not, and together they are 23 of 46 violations.
2. **Suspect the probe when a column is uniform.** Four boxes agreeing is
   the signature of one broken probe, not four healthy boxes.
3. **Stop counting citations as coverage.** 9 scripts mention R-MEASURE;
   none enforce it.

## Evidence

- 59 of 548 commits are correction-class (10.8%). [`git log --all --pretty=%s | rg -ci 'wrong|revert|correct|...'`]
- R-WSLOWNER and R-MEASURE lead at 15 violations each; R-ALIAS 8. [`git log --all`, topic ∩ correction]
- 61 of 193 user messages this session were corrections (31.6%). [`events.jsonl type=user.message`]
- a fleet-wide green verdict hid a fleet-wide failure. [`c96a884`]
- the win tier answered as Linux on 4/4. [`ddfd9c5`]
- the manifest landed in the wrong HKCU. [`ebfc2e0`]
- 9 hard rules, 1 runnable gate before today. [`rg '^## R-' .github/copilot-instructions.md`]
- the audit's own three false verdicts. [`bin/rules-audit.sh` `:trap:` blocks]
