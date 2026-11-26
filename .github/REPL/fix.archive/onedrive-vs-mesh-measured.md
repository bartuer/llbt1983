# "OneDrive copy so slow?" — measured, and the answer is: for box-to-box, yes

User asked 2026-09-10 while the 5 GB container image was in flight. The
question was correct and the numbers changed the plan.

## The comparison that settles it

Same 5,036,574,758-byte image, same two destination boxes:

| route | elapsed | note |
|---|---|---|
| helix → OneDrive → **C02** | ~40 min to become visible | then 13 s to hydrate |
| helix → OneDrive → **C01** | **never arrived** (>60 min) | client stalled at 1 of 3 files |
| **C02 → C01 direct mesh** | **324 s** | `docker save \| gzip \| ssh \| docker load` |

C01 was still missing the file when the mesh transfer had already
finished loading it.

## Where the time actually goes — it is NOT the download

This is the part that looked like "OneDrive is slow" and is not:

```
C02 hydrate of the 5 GB file:  13.3 s   (~385 MB/s)
```

The *download* is fast. The cost is the **upload leg** (helix → Redmond)
plus **per-client sync latency**, and the latter is not uniform:

```
same account, same folder, same moment:
  C02win  ->  3 of 3 files
  C01win  ->  1 of 3 files   <- stalled
```

Both clients run as `bazhou`; helix had finished uploading all three
(attributes `Archive, ReparsePoint` with no `RecallOnDataAccess` pending).
So the variance is in the receiving client, which nothing on our side
controls or can await.

## Per-artifact measurements

| artifact | size | stage on helix | hydrate | time to appear |
|---|---|---|---|---|
| vendor node_modules | 389 MB | 21 s | 47 s | ~3 min |
| OfficeAgent src | 2,204 MB | 165 s | 338 s | <1 min |
| container image | 5,036 MB | 328 s | 13 s | ~40 min (C02) / never (C01) |

## The corrected rule

9.5b and 10.0 already said *mesh for box-to-box bytes*. This confirms it
with the largest artifact yet, and adds the missing nuance:

- **OneDrive earns its place for the FIRST hop only** — helix is on
  `10.18.x` while the fleet is on `10.30.x`, so helix→box goes out to the
  relay and back (measured previously: ~206 MB in ~25 min, unusable).
  OneDrive bypasses that entirely and is the only practical way to seed
  the first fleet box.
- **Box-to-box must use the mesh.** C01 and C02 share the `/17`, and the
  direct path moved 5 GB in 324 s while OneDrive had not delivered it at
  all.
- **Therefore: seed ONE box, then fan out.** For 31 boxes that is one
  OneDrive delivery plus 30 mesh hops — not 31 sync waits whose latency
  we cannot observe or await.

## Why this is also an R-AWAIT point

OneDrive arrival gives you **no completion signal**. There is no event to
await: you poll a directory and guess. The mesh transfer, by contrast,
*returns when it is done* — `docker load` printing `Loaded image:` is a
real terminal signal. Preferring the mesh removes a poll loop, not just
minutes.

## Rule

**Measure the leg, not the service.** "OneDrive is slow" is false — its
download hit ~385 MB/s. The slow legs are the upload and an unobservable
per-client sync queue. Route around the leg that is slow, keep the one
that is fast, and never wait on a transport that cannot tell you when it
finished.
