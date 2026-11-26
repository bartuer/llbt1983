# `git pull` in /workspace/lserver on c16: "not a git repository"

MEASURED 2026-09-25, reported by the user from a shell on c16:

```
root@CPC-bazho-3UU99:/workspace/lserver# git pull
fatal: not a git repository (or any of the parent directories): .git
```

## It is not broken — it is a BUNDLE, and c16 is the only box like this

`/workspace/lserver` on c16 holds 10 entries (`RELEASE.json`,
`substrate.py`, `l-server/`, `wam.py`, `requirement.txt`, `test/`, …)
and **no `.git`**. It was unpacked, never cloned.

Measured across every reachable box, both regions:

```
ODSP        c00 c01 c02 c03 c04 c05 c08 c17   repo  (8/8)
japaneast   cj00, 10.12.0.249                 repo  (2/2)
Sydney      c16                               bundle-no-git   <- the only one
```

So this is not "the lserver layout", it is **c16 specifically** — which
matches the separate finding that c16 never ran any provisioning stage
(plan 31 item 4.3: git and a repo checkout and nothing else — no rg, jq,
node, docker, emacs).

:trap: **THE OTHER `/workspace` DIRS ON c16 *ARE* REPOS, WHICH IS WHY THE
ERROR SURPRISES.** Measured on c16:

| dir | `.git` |
|---|---|
| `/workspace/cluster` | **yes** |
| `/workspace/wwwrootsdx` | **yes** |
| `/workspace/lserver` | **no** |
| `/workspace/L-server` | no |

`git pull` works in the first two, so the third failing reads like
corruption rather than a different delivery mechanism. On c00 the SAME
path IS a repo — so a habit formed on any other box is wrong here, and
wrong in a way that produces a scary-looking fatal error.

## How to update it: re-deliver the bundle, do not pull

`RELEASE.json` records the commit the bundle was cut from:

```json
"repository": { "commit": "a7e591b5793deedcb36e3a45ae05b10cee0c8242", ... }
```

That is the upgrade path — compare/replace the bundle, never `git pull`.
There is no remote configured because there is no repository.

:trap: **DO NOT "FIX" IT BY `git init` + `git remote add`.** That would
turn an unpacked release into a half-tracked working tree whose contents
do not match any commit, and the first `git pull` would then produce
conflicts against files it never authored. The bundle is the unit.

## Status

c16's full stage-1 + stage-2 build is plan 31 item 4.3, in flight in a
concurrent session under a user ruling ("at least make c16 and cj10
finish service stage"). Deliberately NOT touched here: two sessions
provisioning one box over a single tunnel is how a half-built box
happens.
