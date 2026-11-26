# A box can grade READY 13/13 and still hold 133-byte LFS pointers

MEASURED 2026-09-24 on **cj07**, provisioning it from cj00 (plan 25
Phase 7, `25.japan.east.peers/cj07.from.cj01.org.txt`).

## The symptom, and why it points at the wrong thing

`bin/service-provision.sh cj07` returned **rc=0** with every cell green,
and `bin/service-ready.sh cj07` graded **READY 13/13**. The next stage
then failed:

```
$ ssh cj07 'cd /workspace/cluster && bash bin/container-up.sh'
ARCADIA=MISSING:/bin/entry and no arcadia bundle on this box
  (looked in /workspace/cluster/archive, /tmp)
RC=1
```

The message says **"no arcadia bundle on this box"**, so it reads as an
ABSENT file and sends you looking for a transfer that never happened.
`ls -la` shows the bundle sitting right there. Both are "true":

```
cj07  archive/amd64.arcadia.dev.base.azl3.0.tar.gz        133 bytes   <- POINTER
cj00  archive/amd64.arcadia.dev.base.azl3.0.tar.gz   49034304 bytes   <- payload

$ head -c 140 archive/amd64.arcadia.dev.base.azl3.0.tar.gz
version https://git-lfs.github.com/spec/v1
oid sha256:16bacfda625867cb55fe10cba6d8ee44441ab07cf9bb00571584f06d32da91db
size 49034304
```

The file is **present and empty of content**. Same family as the
OneDrive 0-byte trap and the dangling-symlink trap: *the artifact looks
present and is wrong*, so every cheap check passes.

## Why the two existing hydration steps did not cover it

This is the part worth keeping. `service-provision.sh` **already knew**
about the LFS-pointer trap and already fixed it — twice:

| step | object | line |
|---|---|---|
| 4  | `archive/lserver.tar.gz` | :187 |
| 5c | `archive/amd64.emacs30.1_26.04.tar.gz.*` | :597 |

Both hydrate **by content** (`head -c 40 … | grep git-lfs.github.com`),
which is the right test. But each is a hand-maintained `--include=`
list naming *one* object, and every other LFS object in `archive/`
stays a pointer:

```
amd64.arcadia.dev.base.azl3.0.tar.gz          133   <- not in either list
amd64.arcadia.emacs30.1_azl3.0.tar.gz.{00,01,02}    <- not in either list
container-tmux.tar.gz                         131   <- not in either list
microcosmo.tar.gz.{00..07}                    134   <- not in either list
```

> **A fix that enumerates its targets does not generalise to the next
> target.** The trap was known, documented in two comment blocks, and
> defended twice — and still fired, because the defence was a list of
> filenames rather than a property of the directory. The knowledge was
> present; the coverage was not.

It fires *late*, too: hydration is a **stage-2** capability (needs the
repo, `git-lfs`, a credentialled path) but the failure only surfaces in
**stage 3**, where `container-up.sh` trips on it. Stage 2 has no reason
to look and stage 3 has no means to fix — so the gap sits in between,
invisible to both, behind a READY verdict.

## The fix

`bin/service-provision.sh` **stage 3c** (placed after the repo sync,
before 3b — the stage that owns the precondition, per R-REPEATABLE:
"put it in the stage that owns the precondition"). It grades CONTENT,
hydrates what is still a pointer, and **re-grades after the pull**
because `git lfs pull` returning 0 is not evidence.

### Mutation-tested 3/3 — a gate that never fires is not a gate

```
already hydrated      -> ctr-bundles=present              rc=0   no-op, idempotent
genuine LFS pointer   -> ctr-bundles=hydrated             rc=0   REPAIRS it
unresolvable pointer  -> ctr-bundles=POINTER_UNHYDRATED   rc=1   REFUSES, loudly
```

The repair arm is asserted on the **checksum**, never the size:

```
cj07   7ca8d63c74ae134e4fd9d6ec349cd9e9  container-tmux.tar.gz
cj00   7ca8d63c74ae134e4fd9d6ec349cd9e9  container-tmux.tar.gz
```

:trap: **The first mutation attempt was dishonest and looked fine.**
Writing a fake pointer with `oid sha256:deadbeef` tests only the
DETECT arm — it can never hydrate, so it proves the gate refuses and
says nothing about whether it repairs. The honest mutation restores the
real pointer with `git show HEAD:archive/container-tmux.tar.gz`, which
has a resolvable oid. **A negative-only mutation test silently grades
half the gate.**

## The general rule

- **Grade CONTENT, never existence.** `[ -f ]` loves a 133-byte pointer.
  So does `ls`, `du` on a directory, and any file-count check.
- **A remedy in an error string is not evidence the remedy works**, and
  an error naming a file as *missing* is not evidence it is absent.
- When you defend against a class of bug, ask whether the defence is a
  **property** or a **list**. A list needs a new entry for every new
  artifact, and nothing tells you when one is missing.

## Related

- `.github/REPL/25.japan.east.peers/cj07.from.cj01.org.txt` item 2.1, 2.3
- `bin/service-provision.sh` stages 3c (new), 4, 5c
- the same session also measured: **the payload seeder is not the image
  seeder** — cj01 holds the 32 G tree but has no docker at all; cj00 is
  the only image holder in 10.12 (see `25.japan.east.peers/README.md`).
