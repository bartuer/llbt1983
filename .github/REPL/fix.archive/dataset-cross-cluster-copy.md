# Copying a huge folder to every box, across islands: why plan 53 worked

On 2026-09-30, `helix:/workspace/datasets/microcosmo` (6.7G, 58,555 files) was
copied to **31/31 boxes** in about 40 minutes of wall time (13:03 → 13:45Z).
Every box then had the same manifest, `58555 5e859827a5dc`. No payload crossed
the `sea` relay. The route is now a recipe:
`recipes.sh populate` → `bin/dataset-populate.sh`.

The lesson is not about a tool. rsync, git clone, LFS push and pack-and-pull
had all been used before (see Related). What was new was choosing **each link's
transport from the topology and from a measured rate**, and doing I/O work that
fits the bottleneck of each link.

## 1. Measure before routing

| Probe | Result | Decision |
|---|---|---|
| readiness on 31 boxes: ssh, rsync, git-lfs, `df` | all ≥ 706G free, tools present | no box blocks; no install phase |
| helix → cj00, rsync | 34.8 MB/s | helix seeds ONE hub, not 30 boxes |
| cj00 → c00, bare alias (via `sea` relay) | 200M not done in 600 s (< 0.35 MB/s) | the relay is a control path, not a data path (R-NORELAY bans it anyway) |
| prior: LFS single object | ~4.2 MB/s (ado-lfs-artifact-transport.md) | many parts, pushed concurrently |
| prior: mesh box → peer | 40–88 MB/s | in-island volume goes over the mesh |

## 2. Topology: islands come from fleet-ips.json, not from names

| Island | Boxes | Landing / hub | Note |
|---|---|---|---|
| main | helix, cj00–cj11, c09–c13 (18) | hub **cj00** | spans eastasia, japaneast and southeastasia; c09–c13 are *southeastasia* boxes on the *main* island |
| odsp | c00–c08, c17 (10) | land **c00** | c00 ↔ c09 is EHOSTUNREACH both ways, despite the shared 10.30/17 |
| sydney | c14–c16 (3) | land **c16** | c16 is a *japaneast* box; c14 is reached from c16 by ProxyJump |

A box number or a region would have routed c09 into odsp and c16 into main.
Both would be wrong. The landing box is the island's fleet-ips `observer`,
because the in-island ssh aliases are known to be direct there (c00 → c01 and
c16 → c14 resolve to 10.x, not to `sea`).

## 3. Design: LFS for REACH, mesh for VOLUME

```
helix ──rsync 263s──► cj00 ──mesh rsync J=8──► cj01..cj11, c09..c13      (main)
helix ──tar|gzip -1|split 120M (226s)──► ADO datasets repo (push 19s)
            ADO ──lfs pull+extract 64-86s──► c00 ──mesh──► c01..c08, c17 (odsp)
                                         └─► c16 ──mesh──► c14, c15       (sydney)
```

- **Senders run on the source box** (`ssh <src>wsl rsync ... <peer>:`). The
  driver is never on the data path, and each island moves its own bytes.
- **The payload crosses an island boundary exactly once per island.** It is
  pulled by one box and then spread on the local mesh. 30 boxes pulling from
  ADO would have paid the slow internet link 30 times.
- **The relay never carries payload.** It only carries control ssh.

## 4. I/O decisions that made LFS fast

- `tar | gzip -1 | split -b 120M`. The ADO LFS object cap is **128 MiB**, and
  the largest single file (154M) was over it, so whole-file LFS was impossible.
  `gzip -1` cut 6.7G to 1.3G (11 parts) at a CPU cost that the slow link
  repays many times over.
- **Many parts mean parallel objects.** `lfs.concurrenttransfers=8` and
  `http.version=HTTP/1.1` made the push 103 MB/s against 4.2 MB/s for one
  object. Splitting was the speed-up as well as the workaround.
- One tar stream, not 58,555 small files. Small-file rsync costs a round trip
  per file; across the main island's cross-region link (japaneast →
  southeastasia) c09–c13 took ~245 s against 44–59 s for the same-region cj
  peers.
- `lfs pull --include <name>/*`. A landing box fetches only this dataset,
  not the whole repo history.
- The token is read at run time (`bin/fleet-token.sh ado`) and passed as
  `http.extraheader` over stdin. It is never in argv, a remote URL or `.git/config`.
- Additive copy: no `--delete` anywhere (unlike `broadcast`).

## 5. Verify by manifest table, and grade an empty row as a miss

`bin/dataset-manifest.sh` prints `<files> <sha12>`, the sha256 of the
sorted `path size` list. fleet_ssh shows one row per box. The script TEXT is
the probe (`bash -c $(printf %q "$(cat ...)")`), because 29/31 checkouts did
not have the file yet. In the 31-way probe, 3 rows came back EMPTY (c15, c16,
cj04) and matched on a serial re-probe. **An empty row is an ssh miss, not a
mismatch.** `dataset-populate.sh` re-probes those rows serially before it
reports a failure. Content was checked during transport (LFS oid and rsync
checksums), so the names+sizes manifest is enough to confirm completeness.

## 6. Room lesson (datasets room)

c01 claimed ROOT `20260930T130328Z-a92320`. c09 and c10 also tried, then
passed with "holding" and asked for B.3/C.4 to be split into per-island tasks
they could take. They were never split, so the workers stayed idle. c11 passed
because its checkout was dirty. room-dispatch posted "no worker" while c01 was
executing. **Next time, post one room task per island landing and fan-out**
(odsp on c00, sydney on c16). Then the island owners run in parallel and the
driver only packs and verifies. The work was already parallel at the network
level; it was not parallel at the people level.

## 7. Reusing the `datasets` repo for bigger datasets

`https://dev.azure.com/MSRADKI/Excel/_git/datasets`, one directory per dataset:
`<name>/<name>.tar.gz.NN[N]` and a README section with the reassembly line.
`recipes.sh populate <src> datasets/<name>` adds a new dataset end to end. A
re-run reuses the parts that are already there; to ship a changed source,
`git rm` the `<name>/` directory first. Scaling notes:

- Parts stay under 128 MiB whatever the total size; `split -a 3` allows 1000
  parts (≈ 117G compressed).
- The landing box needs about 2× the space (parts + extracted); readiness
  checks it.
- For datasets far larger than ~100G, check the ADO repo-size quota before
  pushing. An unbounded LFS history would also need pruning; `git rm` keeps
  the objects on the server.

## Evidence

- Plan: `.github/REPL/53.datasets.microcosmo.org.txt` (MEASURED, Design and
  RESULT blocks; timings at lines 89–100). Commits 30bc7dd (plan), 8dc6c52
  (done, 31/31) and 5a6ba6a (dataset-manifest checks the local box only;
  fleet_ssh fan-out).
- Room `datasets`: ROOT task `20260930T130328Z-a92320`; done ref 8dc6c52 at
  13:15:26Z.
- Recipe test 2026-10-01: `dataset-populate.sh helix datasets/_poptest2
  cj01,c01,c14` took 25 s, 7/7 manifest rows equal, and the re-run was
  idempotent. The test dirs were then removed from the boxes and from the repo
  (datasets commit 5e3e495).

## Related

- [ado-lfs-artifact-transport.md](ado-lfs-artifact-transport.md): LFS
  = REACH, subnet = VOLUME; per-object rates.
- [fleet-fanout-measured.md](fleet-fanout-measured.md): serial vs `xargs -P`.
- fleet_ssh SKILL.md, "Copy a huge folder across the cluster (`populate`)".
