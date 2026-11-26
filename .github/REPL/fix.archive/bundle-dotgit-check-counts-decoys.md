# "Does the bundle have .git and .github?" — the obvious grep says yes. It doesn't.

MEASURED 2026-09-13 on `archive/lserver.tar.gz` (26.8 MB, 4,834 entries).

## Two greens, one error, counted twice

```
tar tzf lserver.tar.gz | grep -c '\.github'   ->  54     "looks packed"
tar tzf lserver.tar.gz | grep -c '\.git'      ->  54     "looks packed"
```

Two independent probes agreeing at the same number reads like
corroboration. It is one mistake showing up twice. The truth:

```
repo's own .github   ->  0
repo's own .git      ->  0
```

## Trap 1 — every hit was vendored

All 54 are `node_modules/<pkg>/.github/FUNDING.yml`:

```
./node_modules/call-bind-apply-helpers/.github/FUNDING.yml
./node_modules/call-bound/.github/FUNDING.yml
./node_modules/dunder-proto/.github/FUNDING.yml
...
```

Dependency metadata that npm ships, not the repo's directory. **A bundle
can be full of `.github` paths and carry none of its own.** The more
dependencies it vendors, the more confident the wrong answer looks.

## Trap 2 — `.github` contains the string `.git`

So a grep for `.git` matches every one of those FUNDING dirs. That is why
both counts are 54 and why they agree: the second probe is not independent
of the first, it is the same match set.

This is the part that makes the pair convincing. Had `.git` returned some
other number, the discrepancy would have prompted a look.

## The honest probe: anchor, and exclude node_modules

```bash
tar tzf B | grep -cE '^(\./)?\.git/'      # repo's own .git
tar tzf B | grep -cE '^(\./)?\.github/'   # repo's own .github
```

The `/` after `.git` is load-bearing — without it `^\./\.git` still
matches `./.github/`. Anchoring alone is not enough; anchor AND terminate.

Accept both `./x` and bare `x` forms: `tar czf out.tgz ./` produces the
first, `tar czf out.tgz .git .github src` the second. Both are valid
bundles, and a check that only knows the `./` form reports a false 0 on a
well-formed file.

Shipped as `bin/bundle-verify.sh`, which reports the decoy count in its
own column **on purpose**: a bare `0` invites someone to re-run the naive
grep, see 54, and conclude the checker is broken.

:CORRECTED_2026-09-13T15:4x — the anchor above (`^(\./)?\.git/`) has a
THIRD trap of its own, caught the moment `wwwrootsdx.tar.gz` was
refreshed to carry a REAL `.git`+`.github` (per the same day's ruling:
"we should pack .git and .github ... we are not optimize for size, we
are optimize for fast iteration at place").  `make-release.sh` has
ALWAYS packed under one named top-level directory --
`tar -C "$OUT" -czf "$TARBALL" wwwrootsdx` -- so its `.git` lands at
`wwwrootsdx/.git/`, which matches NEITHER `^\./\.git/` nor `^\.git/`.
The two-form table below is missing this third, equally legitimate,
form:

```
./.git/                  bare root packing        (container-tmux.tar.gz)
.git/                    same, no leading ./
wwwrootsdx/.git/         ONE named top-level dir   (wwwrootsdx.tar.gz)
```

Fixed by allowing exactly one optional path SEGMENT before the anchor --
`^(\./)?([^/]+/)?\.git/` -- not unbounded depth (`.*/`), which would
swallow the vendored decoy right back in: `node_modules/<pkg>/.github/`
sits TWO segments deep and still correctly reports 0.  Re-measured after
the fix, same three bundles:

```
BUNDLE                  OWN_GIT  OWN_GITHUB  VENDORED  ENTRIES  VERDICT
container-tmux.tar.gz   0        0           0         6        MISSING
lserver.tar.gz          0        0           54        4834     MISSING
wwwrootsdx.tar.gz       1959     226         0         2412     OK
```

`container-tmux.tar.gz` and `lserver.tar.gz` are UNCHANGED verdicts (a
rootfs tarball genuinely has no `.git`, and lserver's repack per this
same ruling is still owed -- see plan 01 item 3.36c).  `wwwrootsdx.tar.gz`
flips MISSING -> OK because it now IS both refreshed to HEAD and carries
its own `.git`+`.github` for real, not because the check was ever wrong
about ITS narrower claim (0 own_git/own_gh was true of the OLD,
226-entry bundle at measurement time).

Fixture-tested rather than assumed — a checker that has only ever printed
MISSING has not been shown to be able to print OK:

| fixture | own_git | own_github | vendored | verdict | exit |
|---|---|---|---|---|---|
| `./`-prefixed, with a decoy | 2 | 2 | 2 | OK | 1 (mixed run) |
| packed without `./` | 2 | 2 | 2 | OK | **0** |
| neither dir | 0 | 0 | 0 | MISSING | 1 |
| file absent | - | - | - | - | 4 |

## Why it matters

A bundle without `.git`/`.github` **cannot be repaired in place** on a
fleet box — the auth wiring lives in those directories. That is exactly
why the lserver token bridge could not be fixed remotely and needed a
repack upstream. The contents confirm the diagnosis: top-level is `src`,
`dist`, `test`, `node_modules`, `package.json`, `dev.sh`, plus a
`.bundle-rev` marker that extracts EMPTY.

## The repack LANDED — 2026-09-13 22:35

`archive/wwwrootsdx.tar.gz` 6.5 MB → 17.8 MB, commit `b11d040`:

```
BUNDLE                  OWN_GIT  OWN_GITHUB  VENDORED  ENTRIES  VERDICT
container-tmux.tar.gz   0        0           0         6        MISSING
lserver.tar.gz          0        0           54        4834     MISSING
wwwrootsdx.tar.gz       65       226         0         518      OK
```

First OK on a real bundle, and it verifies end to end:

- `git rev-parse HEAD` → `05e10c2`, `git log` works, remote is
  `msradki/wwwrootsdx`. A LIVE repo, not just the bytes of one.
- The commit message claims HEAD `1642a83`; the bundle is `05e10c2`.
  NOT a discrepancy — `1642a83` ("ship .git + .github… repairability, not
  size") is an ancestor, and `05e10c2` is the gc/prune one commit later.
  Verified with `git merge-base --is-ancestor`, not by reading messages.
- `RELEASE.json` claims 450 files; disk has 450. Five sha256 spot-checks
  across `.git/`, `.github/`, `service/dist/` and `pane/` all match.
- **`service/dist/src/service-main.js` is present (12,288 bytes).** The
  previous bundle had ZERO copies of it while its own `bin` pointed there
  — the defect behind every false `MCP=HEALTHY`. Confirmed absent from
  `4057ce5`'s tarball and present now.

### :trap: I re-ran the OLD pattern from memory and called the tool wrong

The script reported `OWN_GIT=65`; my hand grep `^(\./)?\.git/` returned
**0** on the same file. I nearly reported the checker as broken.

The script was right. It had been fixed at 15:39 (`096647f`) to accept a
third packing form — `wwwrootsdx/.git/`, from
`tar -C "$OUT" -czf "$TARBALL" wwwrootsdx` — while my grep was the
pre-fix pattern I remembered writing. **The tool had moved; I had not.**

`git log -p -- bin/bundle-verify.sh` settled it in one command. When a
tool and a hand-run probe disagree, check the tool's HISTORY before
trusting the probe — especially a probe reconstructed from memory.

The fix is `([^/]+/)?` — exactly ONE optional segment, not `.*/`.
Unbounded depth would swallow the decoy right back in, since
`node_modules/<pkg>/.github/` is "some segments then `.github/`". That it
is still bounded is proven by `lserver` continuing to report 0/0/54
MISSING in the same run.

## Status of the repack (lserver — still outstanding)

Not in this checkout as of 2026-09-13 15:24. Searched and came up empty:

- `git pull --rebase msradki master` — no change to `archive/`; newest
  archive commit is still `4057ce5` (container-tmux, Sep 13 03:19).
- `find / -xdev -name '*.tar.gz' -newermt '2026-09-12 16:00' -size +1M` —
  nothing.
- helix / c01 / c02 all still hold the Sep 11 23:46 file, 26,850,524
  bytes. No newer `*server*.tar.gz` anywhere under `/workspace`.

Re-run `bin/bundle-verify.sh` after it lands; `OWN_GIT`/`OWN_GITHUB` must
both be non-zero before the WAM token-bridge work is attempted again.
