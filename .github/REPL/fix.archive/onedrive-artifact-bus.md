# OneDrive as a fleet artifact bus — it works, and the trap is Files-On-Demand

User ruling 2026-09-09: *"we can copy those 3 tar.gz to onedrive"*.
Measured end-to-end the same day. It works — and it **corrects an
earlier finding in this repo**.

## What 9.5b concluded, and why it is no longer true

Item 9.5b measured, on **C01 as `nx`**:

```
Get-Process OneDrive     False   <- client NOT running
C:\Users\nx\OneDrive     empty (0 items)
newest file  2026-09-07  vs NOW 2026-09-08
```

and concluded *"writing into it SUCCEEDS locally and uploads nothing …
the sync engine is per-user and needs an interactive desktop; `nx` has
none."*

The mechanism described is right. The **verdict was wrong**, because it
probed the wrong profile. Re-measured 2026-09-09:

| box | OneDrive process | owner | `C:\Users\bazhou\OneDrive - Microsoft` |
|---|---|---|---|
| helix | running pid 25252 | `bazhou` | present |
| C01 | running pid 19016 | **`bazhou`** | present, 52 items |
| C02 | running pid 34792 | **`bazhou`** | present, 52 items |

The client **is** running on all three boxes — under the *human's*
session, not `nx`'s. `nx` has no OneDrive root of its own (`OD_ROOT=False`
when probed as `nx`), which is exactly what 9.5b saw. But `nx` can read
**and write** bazhou's synced tree:

```
C:\Users\bazhou owner   NT AUTHORITY\SYSTEM
ACL                     BUILTIN\Administrators = FullControl
NX_WRITE                OK
```

So this is R-IDENTITY's artifact bus, already present and already
running: the human's session owns the sync engine, the fleet account
reads the bytes.

## The round trip, measured

Wrote a stamped probe on helix, read it on both boxes:

```
helix   echo "probe-1788977341" > .../fleet/probe.txt
C01     PROBE_CONTENT=probe-1788977341
C02     PROBE_CONTENT=probe-1788977341
```

Then the three arcadia tarballs (644 MB total). **sha256 matches helix
on both boxes**:

| file | sha256 (first 16) | bytes |
|---|---|---|
| `amd64.arcadia.dev.base.azl3.0.tar.gz` | `0830309c9f50d401` | 78,047,850 |
| `amd64.arcadia.dev.rs.azl3.0.tar.gz` | `8f3c71da4bee6fef` | 290,764,142 |
| `amd64.arcadia.emacs30.1_azl3.0.tar.gz` | `3f8c4f7829df5b25` | 274,834,664 |

## THE TRAP — a placeholder passes every naive check

`HKLM\SOFTWARE\Policies\Microsoft\OneDrive\FilesOnDemandEnabled = 1`.

A synced file arrives as a **placeholder**: correct name, correct
`.Length`, and **no bytes on disk**. On the first sweep:

```
dev.base    SIZE=78047850  PLACEHOLDER=True    <- looks perfect, is empty
dev.rs      MISSING
emacs30.1   MISSING
```

`Test-Path` → True. `.Length` → the full size. **Both lie.** Any check
that stops at existence-or-size passes on a file that is not there.

- The attribute to read is `RecallOnDataAccess` (**0x400000**).
- Hydration is triggered by **reading the bytes** — measured **7 s** for
  the 78 MB tarball.
- The two `MISSING` files were sync latency, not failure. Re-read rather
  than concluding.

`bin/od-fetch.ps1` is the receiving half: it hashes each file, which
hydrates and verifies in **one** pass, so a placeholder can never be
reported as present. It reports `was_placeholder` / `still_placeholder`
so the state is visible rather than inferred.

R-AWAIT note: there is no sleep and no timeout in that script. The read
returns when the bytes are actually present — a real completion signal.

## When to use this bus vs the mesh

9.5b's ranking still stands and is **not** overturned:

- **mesh** for box-to-box bytes between machines that already have sshd
  (measured 125 MB/s, and 13 ms vs 806 ms for control traffic);
- **OneDrive** for artifacts that must reach boxes *from a human's
  machine*, or that no box can regenerate — which is exactly the arcadia
  tarballs' case, since they are hand-built inputs, not repo-derivable;
- **rebuild from the repo** for anything derivable (10.0 rule (c)) — an
  18.7 GB image is not worth shipping when the recipe is already on the
  box.

What changed is only that OneDrive is now a **proven** transport rather
than a rejected one.

## Rule

**Probe the profile that owns the service, not the one you happen to be
running as.** 9.5b's "sync client not running" was true of `nx` and false
of the machine. One `Get-Process` in the wrong session closed a working
transport for a day.

And: **for cloud-backed filesystems, existence is not presence.** Verify
by reading the bytes (a hash), never by `Test-Path` or size.

## SECOND FAILURE MODE, 2026-09-10: a 0-byte file that syncs "successfully"

The placeholder trap above has a worse sibling. Staging a 4.0 GB
`augloop-workflows.tar.gz` produced this on the receiving box:

```
SIZE=0   BEFORE_PLACEHOLDER=True    SHA16=e3b0c44298fc1c14
...later...
SIZE=0   BEFORE_PLACEHOLDER=False   SHA16=e3b0c44298fc1c14
```

`e3b0c44298fc1c14` is the SHA-256 of **the empty string**. So the file
went from "placeholder" to "fully materialised" *while containing
nothing* — the sync reported success on zero bytes.

The source was never damaged: helix still held all 4,016,600,210 bytes.

### The tell is the ATTRIBUTES, not the size

Listing the staging folder on the *uploader* separates them instantly:

| file | bytes | attributes |
|---|---|---|
| `officeagent-devlatest.tar.gz` | 5,036,574,758 | `Archive, ReparsePoint` |
| `OfficeAgent-src.tar.gz` | 2,204,942,682 | `Archive, ReparsePoint` |
| `OfficeAgent-vendor.tar.gz` | 389,370,767 | `Archive, ReparsePoint` |
| **`augloop-workflows.tar.gz`** | 4,016,600,210 | **`Archive`** ← no ReparsePoint |

`ReparsePoint` is what the Cloud Files filter sets once OneDrive has
actually taken ownership of a file. Without it the file is sitting in the
folder **un-ingested**, and whatever the other machines see is not
derived from its contents.

**Size is not the discriminator.** A *larger* file (5.0 GB) synced
correctly at the same time, and the OneDrive client was running (2
processes). So this is a stalled or failed ingest, not a documented size
ceiling.

### Rule

**Verify the uploader, not just the receiver.** Before waiting on a
download, confirm the source file carries `ReparsePoint` on the machine
that wrote it. A file with `Archive` alone has not entered the bus, and
every downstream check will describe an artifact that was never sent.

And the hash check earns its place twice over here: `e3b0c44298fc1c14`
should be memorised as "this file is empty". A size check would have
reported `0` and been ignored as a race; a *hash* check names the
content unambiguously.

### What was done instead

Moved the archive out of the OneDrive tree (111 s, all 4.0 GB intact) and
shipped it over the **mesh**, which is the routing
`onedrive-vs-mesh-measured.md` already established for box-to-box bytes.
OneDrive remains correct for the *first* hop off an off-subnet machine —
but a first hop that silently delivers nothing is worse than a slow one,
so the `ReparsePoint` check is now part of using it.

### The fix: SPLIT large files — measured, and it is reproducible

The 4.0 GB single file was re-copied into the tree a second time and
**again sat at `Archive` with no `ReparsePoint`** after 4+ minutes. So
the failure is reproducible for that file, not a transient.

Splitting it into 5 parts of ~900 MB fixed it:

```
split -b 900M augloop-workflows.tar.gz .../al/part-

part-aa  943718400  Archive, ReparsePoint
part-ab  943718400  Archive, ReparsePoint
part-ac  943718400  Archive, ReparsePoint
part-ad  943718400  Archive, ReparsePoint
part-ae  241726610  Archive, ReparsePoint
```

All five ingested, all five arrived, and reassembly on the far box was
**byte-exact**:

```
cat part-* > aw.tar.gz
BYTES=4016600210   SHA16=bcabc00138438cd0    <- identical to the source
```

Note this does **not** contradict the 5.0 GB image that synced fine —
whatever the client tripped over here, raw size is not a clean
threshold. Treat splitting as the cheap, reliable mitigation rather than
hunting for the exact limit:

- keep individual artifacts **under ~1 GB** when using this bus;
- verify `ReparsePoint` on the uploader before waiting;
- verify the reassembled **hash** on the receiver, never the size.
