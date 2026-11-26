# `archive/` arrives as LFS POINTERS, and `container-up.sh` untars them happily

MEASURED 2026-09-24 on **cj06**, during plan 25 Phase 7 (`cj06.from.cj00`).

## The symptom accuses the wrong file

`bin/container-up.sh` exited 1 with two adjacent, contradictory lines:

```
ARCADIA=re-unpacked-from:/workspace/cluster/archive/amd64.arcadia.dev.base.azl3.0.tar.gz
ARCADIA=MISSING:/bin/entry and no arcadia bundle on this box (looked in ...)
```

It found the bundle, reported unpacking it, and `/bin/entry` still did
not exist. The assert names `/bin/entry` and the arcadia *stage*, so the
natural next move is to debug the container, the image, or the tar
layout. All three are fine.

## The discriminator

```
ls -l amd64.arcadia.dev.base.azl3.0.tar.gz   ->  133 bytes
head -c 60 ...                               ->  version https://git-lfs.github.com/spec/v1
gzip -t ...                                  ->  NOT A GZIP
```

The file is a **git-lfs pointer**, not the payload. This is the trap the
repo contract already names — *"`[ -f ]` loves a 133-byte pointer"* — and
the same family as Phase 0's `test -d` trap and the dangling-symlink
trap: **the artifact is present and is wrong.**

Why it stayed silent: the untar is `docker exec -i ... tar -zxf -
< "$AB" >/dev/null 2>&1`. `tar` fails on the 133-byte pointer, the error
goes to `/dev/null`, and the `emit ARCADIA re-unpacked-from:` line runs
unconditionally afterwards — it reports the *attempt*, not the *result*.

## Scope — it was never one file

13 of 19 archive artifacts on cj06 were pointers; cj00 held all 19
hydrated:

| artifact | cj06 | cj00 |
|---|---|---|
| `amd64.arcadia.dev.base.azl3.0.tar.gz` | 133 B pointer | 49 MB payload |
| `container-tmux.tar.gz` | 131 B pointer | 471 KB payload |
| `tserver.tar.gz` | 130 B pointer | 18 KB payload |
| `wwwrootsdx.tar.gz` | 133 B pointer | 18 MB payload |
| `amd64.arcadia.emacs30.1_azl3.0.tar.gz.{00,01,02}` | pointers | payload |
| `microcosmo.tar.gz.{00..08}` | pointers | payload |
| `lserver.tar.gz`, `amd64.emacs30.1_26.04.tar.gz.{00,01}` | payload | payload |

**The mixed state is the nasty part.** Three artifacts WERE hydrated, so
any spot-check that happened to land on `lserver.tar.gz` would conclude
the archive was fine.

## Repair, and how it was verified

Over the intra-region peer link (cj00 -> cj06), then verified by
CHECKSUM — never by rsync's exit code, per the contract's
*"assert on the checksum ... never on the transfer's exit code"*:

```
rsync -a --partial --inplace --files-from=<the 16 pointers>   18 s  (~1.4 GB)
md5sum both ends, diff'd                                      ALL 19 FILES MATCH
pointers_remaining                                            0
```

Then `container-up.sh` -> rc=0, `ARCADIA=present`, `API=healthy`.

## The durable fix belongs upstream, in TWO places

This is not a cj06 defect. The pointers arrived with the box's own git
checkout, so **every box provisioned without LFS hydration has them**,
and the failure only surfaces a stage later, in a message that blames
the container.

1. **`service-provision.sh`** — hydrate `archive/` (`git lfs pull`) and
   FAIL if any artifact is still a pointer. The provisioner is the stage
   that owns the precondition; repairing it in `container-up.sh` is the
   "fix in the wrong stage" R-REPEATABLE warns about.
2. **`container-up.sh`** — assert the bundle is a real gzip *before*
   untarring, so it dies naming the BUNDLE:

   ```bash
   head -c 40 "$AB" | grep -q git-lfs.github.com &&
       die ARCADIA "LFS_POINTER_NOT_PAYLOAD:$AB (run: git lfs pull)"
   gzip -t "$AB" 2>/dev/null ||
       die ARCADIA "NOT_A_GZIP:$AB"
   ```

   and stop emitting `re-unpacked-from:` for an untar whose exit code was
   discarded — report the outcome, not the attempt.

**A cheap general lesson:** any check of the form "does the artifact
exist" (`test -d`, `[ -f ]`, a file count, a `du` total) is defeated by
LFS pointers, truncated transfers and interrupted syncs alike. The
honest check opens the file and asserts on its CONTENT — a magic number,
a named inner file, a checksum.
