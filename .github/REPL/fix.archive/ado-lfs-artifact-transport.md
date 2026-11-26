# ADO git-LFS as the cross-region artifact transport — MEASURED

Status: **works unattended**. Measured 2026-09-11 from the WSL container on
helix against `https://dev.azure.com/MSRADKI/Excel/_git/wwwrootsdx`.

This reverses an earlier conclusion in plan 01 item 3.18 that the LFS route
"needs a human". It does not. The earlier test hit a different repo.

## 1. The numbers

Run with `GIT_TERMINAL_PROMPT=0`, so an interactive prompt would **fail
fast** rather than hang — that is what makes this an unattended result and
not a lucky one.

| step | result | time | rate |
|------|--------|------|------|
| `git ls-remote` | RC=0 | — | moves no data |
| `git clone` (pointers only) | RC=0 | 11 s | — |
| `git push` 50 MB LFS object | RC=0 | 36 s | ~1.4 MB/s |
| `git lfs pull` 50 MB object | RC=0 | 12 s | ~4.2 MB/s |
| sha256 round trip | **match** | — | `80202d6b…` |

Compare against the other two routes this fleet has measured:

| route | rate | covers |
|-------|------|--------|
| helix → box (relay) | ~122 KB/s | anything |
| **ADO LFS** | **~4.2 MB/s down** | **all 3 regions** |
| box → box (mesh, same /17) | 15–57 MB/s | same subnet only |

LFS is ~34× the relay and ~10× slower than the mesh. That ordering is the
whole design: it is not the fast path, it is the path that *reaches*.

## 2. Why the earlier test said "needs a human"

The earlier probe pushed to **`wam`**, not `wwwrootsdx`:

```
wam         -> git lfs env: Endpoint=.../wam.git/info/lfs        (auth=none)
wwwrootsdx  -> git lfs env: Endpoint=.../wwwrootsdx.git/info/lfs (auth=basic)
```

Same host, same GCM helper, same ssh session — different credential state.
`auth=none` stalls; `auth=basic` resolves silently.

The tell was already in the evidence and was misread: `git ls-remote`
**transfers no data**, so a hang there can never be a bandwidth symptom —
but it was attributed to "GCM cannot prompt under BatchMode" instead of
"this endpoint has no credential".

> **A hang is not self-explaining.** Always record *which endpoint* hung and
> what `git lfs env` reports for it, before generalising to "auth is broken".

## 3. The silent trap: `.gitattributes` does NOT make an LFS object

On a **fresh clone**, a 50 MB file matching a tracked pattern was committed
as a **raw blob** — no error, no warning:

```
$ git check-attr filter -- archive/probe-50m.tar.gz
archive/probe-50m.tar.gz: filter: lfs       # attribute resolves...
$ git config --get-regexp '^filter\.lfs'
                                            # ...but NO filter is defined
```

Git resolves the attribute to a filter name, finds no such filter
configured, and stores the bytes verbatim. `git lfs ls-files` prints
nothing, which reads as "no LFS files here" rather than "your LFS file
silently isn't one".

**Fix — required once per clone:**

```bash
git lfs install --local
```

**Verify by content, never by `.gitattributes`:**

```bash
git cat-file -p HEAD:archive/foo.tar.gz | head -1
# must read: version https://git-lfs.github.com/spec/v1
```

This is the same failure *class* as the OneDrive 0-byte bug
(`onedrive-artifact-bus.md`): **the artifact looks present and is wrong.**
Both are caught only by checking content, and missed by every check that
looks at names, sizes, or status.

## 4. Split large bundles into parts

LFS concurrency (`lfs.concurrenttransfers`) applies **across objects, not
within one**. A single large object is pinned to the single-stream rate no
matter how the client is tuned — an independent benchmark measured 3.93 MB/s
for one 114 MB object, matching our 4.2 MB/s.

So a 308 MB bundle shipped as one object takes ~75 s at best, while the same
bytes in 4 parts transfer concurrently. Note this is the same remedy the
OneDrive route needed, for an unrelated reason.

## 5. The pattern

**PRECONDITION — this is a STAGE-2 transport. It cannot bootstrap a box.**

Every arrow below is ssh, so the landing box *and* every peer must already
have passed stage 1 (`ssh <box>wsl` answers). A bare box cannot be seeded
by any of this: a customization group runs as LOCAL SYSTEM, and **every**
`wsl` verb refuses that context — including `wsl --import` with a real
560 MB tarball (re-tested 2026-09-08; see the header of `bin/provision.ps1`).
There is no WSL to receive bytes, and no way to create one from REST.

Stage 1 itself moves almost nothing of ours: `provision.ps1` is ~17 KB over
REST, carrying ssh keys, sshd config, `.wslconfig` and a scheduled task. The
bulk it needs — the OpenSSH capability and the Ubuntu distro (~511 MB
installed, measured on C02) — the box pulls **itself** from Microsoft, on
its own link, 31 boxes in parallel, at zero cost to our relay. That is the
same "derive, don't ship" rule as 10.0, applied to the base layer.

```
   stage 1: ~17 KB (ours) + distro pulled box<-Microsoft, in parallel
            |
            v   ssh <box>wsl answers
   ADO (LFS, archive/*.tar.gz)
            |  ~4 MB/s, ONCE PER REGION
            v
   region landing box  --rsync-->  peer
                       --rsync-->  peer    15-57 MB/s, delta-aware
```

1. Track big artifacts under `archive/*.tar.gz` in **`wwwrootsdx`** — an
   MSRADKI repo already configured for this. No need to push build output
   into another team's `wam`; that also settles the consent question.
2. `git lfs install --local`, then pull **once onto one box per region**.
3. `rsync` to same-subnet peers.
4. Split anything large into parts.

**One landing box per region, not one globally.** The mesh only works
inside a subnet, and the fleet spans three:

| region | gateway | boxes |
|---|---|---|
| southeastasia | 10.30.0.1 | 16 |
| centralindia | 10.26.0.1 | 14 |
| eastasia | 10.18.0.1 | 1 (helix — is its own landing) |

So 31 boxes cost **3 cross-region legs + 27 local copies**, not 31 slow
legs. A single global landing box cannot reach the other two regions at
all — centralindia and southeastasia cannot mesh with each other.

**A plain clone does NOT get the LFS rate.** Only paths matching
`archive/*.tar.gz` ride LFS. `archive/` is empty today, so cloning
`wwwrootsdx` currently takes the ~0.85 MB/s git path. The LFS leg pays off
only once bulk artifacts are actually placed in `archive/`.

## 6. Independently confirmed

`wwwrootsdx`'s own
[`provision-transport-baseline.md`](/workspace/research/wwwrootsdx/.github/REPL/fix.archive/provision-transport-baseline.md)
reached the identical conclusion from separate measurements: 3.9–8.3 MB/s
region→box over LFS versus 40–88 MB/s box→peer over rsync. Two independent
runs, same shape — that is why the seed-once-fan-out rule is treated as
settled rather than provisional.

Its one open item — "the true cross-region number is still unknown, every
route to C02 is down" — is now partly closed: C02 is reachable again
(`cpcbazhopmbmnwsl`, git-lfs 3.7.1 present). What remains unmeasured is an
LFS pull executed **on C02 itself**; the numbers above were taken from
helix. Do not quote them as a C02 result.

## 7. Which channel for which payload — the routing table

Added 2026-09-11 after the question "Excel, OfficeAgent and WebView2,
tar.gz package for container are big — install on each box or fan out via
inner subnet channel?"

The answer is **not uniform**, and size alone does not decide it. The rule
is 10.0's: **ship what cannot be derived, derive the rest** — where
"derivable" means *the box can fetch it from a Microsoft endpoint on its own
link, in parallel with 30 other boxes, at zero cost to our relay.*

| payload | size (measured) | route | why |
|---|---|---|---|
| container image `officeagent:devlatest` | **20.9 GB** | subnet | no registry to pull from — `container-up.sh:35` says SHIPPED, not built |
| Excel DevMain payload | ~4 GB | **box itself** | `setup.exe /download` from the DevMain CDN |
| WV2 149 pinned tree | 308 MB | LFS → subnet | cannot be derived |
| devbase tarballs (3) | 644 MB | subnet | cannot be derived |
| wwwrootsdx repo | 159 MB | LFS → subnet | cannot be derived |

**Excel is the odd one out**: second largest, and the one we should *not*
ship. A Microsoft CDN measured 5.5× ADO's single-stream rate, so shipping it
would push 4 GB through us to replace a download the box does better itself.

**The container image is the opposite case** and the reason this table
exists. At 20.9 GB, LFS would take **~83 minutes per region** at the
measured 4.2 MB/s — and LFS concurrency is across objects, not within one,
so that cannot be tuned away. The mesh moves it at 15–57 MB/s with no
credential (a 5.0 GB image measured at 324 s / ~15 MB/s).

### The two channels are complementary, not competing

```
LFS     = REACH    crosses all 3 regions · ~4.2 MB/s · needs a repo
subnet  = VOLUME   15-57 MB/s · no credential · same /17 only
```

Pick by **size** and by **whether the destination shares a subnet with a box
that already has the bytes** — never by preference. For the 20.9 GB image
LFS is a poor *seed* too; the cheapest measured seed for a region's first
box remains OneDrive (5.0 GB in ~40 min), with the 0-byte trap guarded.

**Verify a shipped image by Id, not size.** `docker save | ssh | docker load`,
then compare `docker image inspect --format '{{.Id}}'` on both ends. The
OneDrive failure in §3's sibling doc produced a *correct-looking size with
zero bytes* — size and name are exactly the properties that lie.

---

## 2026-09-23 — cj00 (japan east): the "jump via helix is closer" idea, measured

Provisioning cj00 raised a reasonable hypothesis: helix is in `eastasia`,
geographically near `japaneast`, so pulling through helix should beat
pulling from ADO. **The measurements say route through nothing — but they
also say the underlying link is real, and that is the useful part.**

### What was measured

| leg | rate | note |
|---|---|---|
| cj00 → ADO, one 49 MB LFS object | **4.35 MB/s** (49 MB in 11 s) | matches the 4.2 MB/s above |
| cj00 → ADO, all 19 objects | 32 s total | one command |
| helix → cj00, raw 50 MB over ssh | **16 MB/s** | ~3.7x the ADO leg |

### Why the faster link still does not make a faster provision

`git lfs pull` on cj00 talks to
`dev.azure.com/.../cluster.git/info/lfs` **directly**. helix is not on that
path and inserting it does not remove a hop, it ADDS one:

```
today   cj00 --------------------> ADO          4.35 MB/s, ONE leg
via hx  helix --> ADO (4 MB/s) then helix --> cj00 (16 MB/s)
```

The second form cannot beat the first because it still pays the ADO leg —
on helix instead of cj00 — and then pays a second copy. It is strictly
more work unless helix **already holds** the bytes. MEASURED: it does not.
helix has no `/workspace/cluster/archive/*.tar.gz` at all, so the first
action of a "via helix" provision would be the very ADO pull it was meant
to avoid.

:trap: **"GEOGRAPHICALLY CLOSER" IS NOT "FEWER HOPS", AND ONLY HOPS COST
HERE.** The 4.35 MB/s is not a distance limit -- the repo already recorded
an independent benchmark hitting 3.93 MB/s for a 114 MB object from a
different continent, and this fleet measures ~4.2 MB/s from three regions.
It is the ADO LFS endpoint's own ceiling. A closer *peer* does not raise
it; it only helps when it lets you skip the endpoint entirely.

### When routing through helix IS right

The 16 MB/s link is worth having, for the case where the bytes are already
on one side:

* **fan-out of a big artifact to several japan east boxes** — pull from
  ADO ONCE onto any box in the region, then `fleet-fanout.sh`-style peer
  copies at 16 MB/s. The ADO leg is paid once instead of N times.
* **an artifact that is not in git at all** (a built image, a tarball) —
  there is no endpoint to pull from, so peer copy is the only route.

The rule the numbers support: **use ADO LFS to get bytes INTO a region,
use the peer link to move them AROUND one.**

### The surprise worth recording: helix ↔ cj00 is DIRECT, across regions

helix is `10.18.2.161/17`, cj00 is `10.12.0.153/17` -- different regional
blocks -- and helix dials `10.12.0.153:2200` successfully, answering
`SSH-2.0-OpenSSH_10.2`. So the "10.x mesh does not span regions" assumption
that justified the sea tunnel is **not universally true**: these two
blocks are routable to each other.

That does not make the tunnel redundant -- THIS DRIVER still has no route
to either box, which is why `ssh cj00` goes via `sea` -- but it does mean a
region-to-region peer copy is available without the relay, and a future
mesh config could exploit it.

**Followed up in `cross-region-ip-mesh.md`**, which corrects the wording
above: what is proven is that the one live host on each side reaches the
other, NOT that the /17s are peered (there is no second live box in either
block to test with). That note also carries the reachability matrix, the
paired control proving the 10.30 edge is filtered rather than unrouted,
and the `sea` vs direct-link split for driving a provision from helix.
