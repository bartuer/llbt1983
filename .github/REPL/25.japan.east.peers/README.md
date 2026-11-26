# `25.japan.east.peers/` — one peer-to-peer sub-plan per box

Sub-plans for plan 25 Phase 7's fan-out. **One file per DESTINATION
box**, named `cjNN.from.cjMM.org.txt`, so each pairing is an executable
unit that can be run, graded and committed independently.

    (link "../25.japan.east.from.helix.org.txt" 1)

## Why per-pair files and not one big phase

The fan-out is N independent transfers that share nothing but a source.
A single phase would serialise them in the reader's mind and hide which
pair failed. One file per pair means:

- a failed pair is a file you re-run, not a line you hunt for;
- pairs are safe to `/fleet` (no shared state — different destinations,
  different sources, no common sweep dir);
- the seeder's own readiness is a PRECONDITION the file states, so a
  pair cannot silently run from a box that has nothing to give.

## The tree — user ruling 2026-09-24

> "levery all of them like cj00 -> cj06, cj01 -> cj07, cj02 -> cj08,
>  cj03 -> cj09, cj04 -> cj10, cj05 -> cj11, kind of our fleet_ssh
>  broadcast method"

Six seeders, six destinations, one wave. This is the shape
`bin/fleet-fanout.sh` already argues for in its own header:

> **WHY A TREE.** Pushing from one box to four is FOUR serial trips
> through ONE uplink — the source's NIC is the bottleneck and every
> extra box adds a full transfer time. A tree makes each box a SEEDER
> the moment it has the bytes, so wall time grows with the DEPTH
> (log N), not the COUNT (N).

| pair | source | dest | status |
|---|---|---|---|
| 1 | cj00 | cj06 | source READY, payload COMPLETE |
| 2 | cj01 | cj07 | **DONE 2026-09-24** — G1 READY 13/13, G2 6/7, G3 clean |
| 3 | cj02 | cj08 | **source payload INCOMPLETE** — see below |
| 4 | cj03 | cj09 | **DONE 3/3** — source was repaired before this run; READY 13/13, harness 6/7, CLEAN-BORN |
| 5 | cj04 | cj10 | **DONE 3/3** 2026-09-24 — source re-measured COMPLETE |
| 6 | cj05 | cj11 | source **READY, payload COMPLETE** (re-measured 2026-09-24); **dest cj11 BLOCKED** — VM stopped, needs a human logon |

## :trap: A SEEDER THAT DOES NOT HOLD THE PAYLOAD IS NOT A SEEDER

MEASURED 2026-09-24, before writing these files — which is the only
reason the tree above is not already broken:

```
cj00  32G   .git 16G   scripts/dev-loop-tmux.sh  y
cj01  32G   .git 16G   scripts/dev-loop-tmux.sh  y
cj02  24G   .git 16G   scripts/dev-loop-tmux.sh  n     <- INCOMPLETE
cj03  24G                                        n     <- INCOMPLETE
cj04  25G                                        n     <- INCOMPLETE
cj05  25G                                        n     <- INCOMPLETE
```

:RE-MEASURED_2026-09-24 — **cj05 has since been repaired** and is a
complete seeder: 32 G, `scripts/dev-loop-tmux.sh` present, and
`git rev-parse HEAD` = `e0ad55a42d`, byte-identical to cj01's. Graded
against cj01 as a known-good control in the same command. The snapshot
below is kept as the state that justified the preconditions; re-measure
cj02–cj04 before trusting their rows too.

cj02–cj05 carry **24–25 G of a 32 G tree**. They are the four transfers
that were stopped mid-flight at the 2026-09-24 handoff and later resumed
by `service-provision.sh` — whose `test -d /workspace/OfficeAgent` guard
saw a directory, called it `present`, and skipped the sync.

> **`test -d` cannot tell a complete tree from an interrupted one.**
> Same family as the LFS-pointer trap (`[ -f ]` loves a 133-byte
> pointer) and the dangling-symlink trap: the artifact looks present
> and is wrong.

The file count matches (79 top-level entries) and `.git` is the right
size, so every cheap check passes. The discriminator is a **named file
the consumer actually opens** — `scripts/dev-loop-tmux.sh`, the one
`container-up.sh` needs to wrap the api tmux session. Absent it,
`harness-ready.sh` reports `H2_API=nosess`, which reads as an
api-server fault.

## :trap: THE PAYLOAD SEEDER IS NOT THE IMAGE SEEDER

MEASURED 2026-09-24 while running pair 2. Each sub-plan says
`ssh cjMM 'docker save officeagent:devlatest | gzip -1'` against its
**payload** source. That line cannot run on five of the six sources:

```
cj00  docker=/usr/bin/docker  image=sha256:1c76b9badab6...   <- the ONLY holder
cj01  docker=none  cj02  docker=none  cj03  docker=none
cj04  docker=none  cj05  docker=none  cj06  docker=none
cj08  docker=none  cj09  docker=none  cj10  docker=none  cj11  docker=none
```

Ten boxes answering identically is the positive control that the probe
works and `none` is a real reading, not a broken query.

**The two artifacts have different holders.** The 32 G OfficeAgent tree
lives on cj00/cj01; the 18.7 GB image lives only on **cj00**. Phase 0
grades the *tree* — passing it does not qualify a box to seed the
*image*, and the shared word "source" hides that. cj00 is in 10.12, so
routing the image from it is still an intra-region peer copy.

> **Grade each artifact at its own holder.** A plan naming one source
> for two artifacts reads as though one box has both.

**Consequence for the tree:** pairs 3–6 must repair their source first.
Each sub-plan states this as a precondition with the exact check, rather
than assuming the seeder is good because it is `READY` at stage 2 —
stage 2 does not grade the OfficeAgent tree at all.

## Running one

```bash
# from the DRIVER that can reach both ends (cj00 is inside 10.12)
/exec_plan .github/REPL/25.japan.east.peers/cj06.from.cj00.org.txt
```

Pairs with a green precondition are safe to run in parallel; cap the
wave at 3–4. Four parallel 32 G rsyncs from *one* source saturate the
sender — but these are six *different* sources, which is the whole point
of the tree.
