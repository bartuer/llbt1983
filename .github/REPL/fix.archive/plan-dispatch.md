# plan-dispatch — one desire, N boxes, one true state

Deliverable of plan 37 (`.github/REPL/37.plan.dispatch.org.txt`), child
of 33. Plan 27 routes ONE plan to NAMED boxes. This file covers the
three things 27 left out: **who edits the plan file when N boxes run it
at once**, **where the plan lives so N boxes can read it**, and **which
box gets which unit**.

---

## 1. The write race — MEASURED, and the first three answers were wrong

Item 1.1 asked which of three conflict strategies survives N sessions
flipping `[ ]`→`[X]` in one org file on N boxes. It was measured on a
toy 3-unit plan against a real bare git remote (`/tmp/p37/exp*`,
2026-09-26), not argued.

### :trap: THE FIRST EXPERIMENT WAS A FALSE GREEN, AND IT PASSED 3/3

Round 1 gave every unit its own well-separated phase, with blank lines
between them, and *every* strategy came back clean:

```
OPTION B  branch per unit, orchestrator merges   CONFLICTS=0   6/6 [X]
OPTION B2 all three push master directly         6/6 [X]  (2 retries)
OPTION A  one plan file per unit                 6/6 [X]  (2 retries)
```

That result is real and it is useless. It proves only that git's
line-wise merge handles hunks separated by unchanged context — which
was never in doubt. A plan doc has two shapes that experiment
carefully avoided, and **both of them break**:

| shape | what every unit touches | round-1 had it? |
|---|---|---|
| S1 the Goal counter | ONE line, `* Goal [N/M]`, read-modify-write | no — no unit bumped it |
| S2 adjacent items | neighbouring lines, a group split by ITEM not phase | no — phases were 4 lines apart |

**Design the adversarial case first.** A concurrency experiment whose
writers never touch the same line is a test of nothing, and it will
report success.

### S2 — adjacent lines: LOUD, and therefore the safe failure

Three units flipping `X.1`, `X.2`, `X.3` inside one group:

```
  1 push ok try=1
  2 >>> REBASE CONFLICT in: plans/toy.org.txt
  3 >>> REBASE CONFLICT in: plans/toy.org.txt
  --- master now ---
  | * Phase X — one group, three units [1/3]
  |   - [X] X.1 first
  |   - [ ] X.2 second       <- unit 2 finished.  Master disagrees.
  |   - [ ] X.3 third
```

git needs at least one unchanged line between hunks; three consecutive
`- [ ]` lines do not have one. This is the *good* failure: it stops,
it names the file, a human or the orchestrator has to look.

**Consequence for G2 (SPLIT): the unit must be a work-item GROUP
(`* Phase`), never an individual item.** The plan's own dependency
boundary and git's merge boundary turn out to be the same boundary.

### S1 — the Goal counter: SILENT, and therefore the dangerous failure

Three units each bumping `* Goal [N/3]` by one, from phase-disjoint
items so nothing else collides:

```
  A push ok try=1
  C rebased try=1 ; C push ok try=2
  B rebased try=2 ; B push ok try=3       <- every push SUCCEEDED
  --- master now ---
  | * Goal [1/3]                          <- THREE units done.  Says one.
  | * Phase A [1/1] DONE  - [X] A.1
  | * Phase B [1/1] DONE  - [X] B.1
  | * Phase C [1/1] DONE  - [X] C.1
```

**Zero conflicts. Zero rejected pushes. Non-zero data loss.** Nothing
in that transcript looks wrong; you have to read the file to find it.

Isolated, the mechanism is git behaving exactly as documented:

```
master  : * Goal [1/3]                     (unit C's bump landed)
rebase unitB, whose diff is also [0/3]->[1/3]
git: Successfully rebased and updated refs/heads/unitB
result  : * Goal [1/3]     items [X] = 2   <- two units, counter says one
```

Rebase replays a *diff*, and `[0/3]→[1/3]` applied to a file already
reading `[1/3]` is an already-applied patch, which git drops without
complaint. A counter is a **read-modify-write on a line every writer
owns**, and git has no compare-and-swap. Three increments, one survivor
— the lost-update problem, in an org file.

**POSITIVE CONTROL** (R-MEASURE: a failure alone is ambiguous between
"the target is broken", "the environment blocks it" and "my test is
wrong"). The identical three edits, applied serially by one writer:

```
C1  SERIAL:      * Goal [3/3]        <- the editor function is correct
    CONCURRENT:  * Goal [1/3]        <- the concurrency is what loses
```

So the bug is not the `sed`, not the toy plan, and not the counting.

### Option (a) alone does NOT fix it — an append is not conflict-free

The obvious repair is 37's option (a): one file per unit, and each unit
*appends* its verdict to a shared rollup instead of editing a counter.
Append-only is supposed to be race-free. Measured:

```
C3  three boxes append one line each to plans/units/DONE.jsonl
    B >>> CONFLICT: plans/units/DONE.jsonl
    C >>> CONFLICT: plans/units/DONE.jsonl
    DONE.jsonl rows = 1   (want 3)
```

**"Append-only" is a property of the WRITER, not of the MERGE.** Three
writers adding different lines after the same last line is a textbook
content conflict. Splitting the plan into per-unit files moved the
collision off the plan and onto the rollup; it did not remove it.

### What actually works — and the one line that makes it work

```
plans/units/report.jsonl merge=union        # .gitattributes
```

`merge=union` takes BOTH sides of a conflicting hunk instead of
refusing. With it, plus per-unit files, plus **no stored counter
anywhere**:

```
F1+F2  report.jsonl rows = 3 (want 3) · items [X] = 3 (want 3)
       conflict markers  = 0 (want 0)
       DERIVED goal      = [3/3]
F3     10 consecutive 3-way concurrent waves:  10/10 clean
       (no drops, no duplicates, no conflict markers)
```

**NEGATIVE CONTROL** — same wave, same code, `.gitattributes` deleted:

```
F4  rows WITHOUT union = 1        <- union is what did it, nothing else
```

Union's known hazard (it can interleave two sides of a hunk into
nonsense) is harmless here *because* the format is one self-contained
JSON object per line: any interleaving of whole lines is still a valid
log, and order is not load-bearing since the orchestrator derives state
by `sort -u` over unit keys, not by position.

### RULING for 37 — three rules, each bought by a measurement

1. **A dispatch unit is a work-item GROUP (`* Phase`), one file per
   unit.** Parent plan links children. (S2: item-level splitting puts
   two writers on adjacent lines.)
2. **NO SHARED COUNTER IS EVER STORED.** The parent's `[N/M]` is
   DERIVED from the rollup at read time. A stored counter on a
   multi-writer file is a lost update that reports success. (S1, C1,
   C2.)
3. **The rollup is JSONL + `merge=union` in `.gitattributes`, one
   self-contained object per line.** Without the attribute it is not
   append-only, it just looks like it. (C3, F1–F4.)

Option (b) branch-per-unit is not wrong, but it buys nothing option (a)
does not, and it costs a merge step that must run somewhere — which is
another orchestrator-liveness dependency. Option (c) "only the
orchestrator edits the plan" is a special case of rule 2 that also
serialises every `[X]`, so it is strictly slower for the same
guarantee.

**This retires 33-F6's `/tmp/plan-route.registry`**: a driver-local file
cannot be the state of a fleet, and the union-merged JSONL in the repo
is the replacement any box can read (item 1.4).

---

## 2. Repo bootstrap — where a new repo lives, who pushes (item 1.2)

MEASURED 2026-09-26 from `CPC-bazho-S71MJ` (distro), token from
`bin/fleet-token.sh ado` (:11435, WAM), never GCM.

### ADO: the whole lifecycle is non-interactive, and it already works

```
POST  MSRADKI/Excel/_apis/git/repositories {"name":"p37-scratch-…"}  -> 201
git push (credential.helper= + http.extraheader bearer)              -> rc=0
ls-remote tip == local HEAD                                          -> match=YES
DELETE  …/repositories/<id>                                          -> 204
GET     …/repositories/<name>                                        -> 404  (gone)
```

Permission bits on `repoV2/<Excel project>` (namespace
`2e9eb7ed-…` Git Repositories): CreateRepository(256)=true,
GenericContribute(4)=true, ForcePush/…(512)=true. CONTROL: the same repo
list unauthenticated → 302 (sign-in redirect), so the 200 was the token.

Per box (R-FLEET), token minted locally + `ls-remote` of `cluster`:

```
cj01 tok_len=2463 rc=0   cj06 tok_len=2464 rc=0   cj07 tok_len=2464 rc=0
cj10 tok_len=2464 rc=0   c01  tok_len=2471 rc=0
```

So every box that runs a unit can clone AND push with no human and no
stored secret. The distribution path is plan 27's existing pull
(`plan-route.sh`), unchanged — a new repo is just a different URL.

### GitHub: no route today

- `printf 'host=github.com' | git -c credential.helper= credential fill`
  → `unable to get password`, rc=128; no `gh`, no `GH_*`/`GITHUB_*` env.
- Plan 18: `ghe` in this estate means *stock github.com instead of the
  proxy*, NOT GitHub Enterprise — no `*.ghe.com` tenant exists anywhere.
- `c01bazhou-github-push-needs-interactive-oauth.md`: a github.com push
  needs one interactive OAuth per account, which ssh cannot supply.

### RULING (37-I1 closed by measurement, reversible)

**New repos default to ADO `MSRADKI/Excel`**, created by REST with the
tserver token, pushed with `credential.helper=` + bearer header. GitHub
is opt-in per repo once a human has minted a github.com credential.
Reversible: a repo's remote is one `git remote set-url`; nothing is
published by picking a default.

:trap: `origin` in older checkouts may still be `ardincubation` (see
`push-blocked-was-wrong-remote.md`) — dispatch must use the explicit
`MSRADKI` URL, never "the checkout's origin".

---

## 3. Placement inputs — one integer gate per resource (item 1.3)

MEASURED 2026-09-26 from cj01 (island `main`), probe script run per box
over `<box>wsl`, `parallel --tag`. Plans 34 (slots) and 35 (telemetry
JSON) have NOT shipped their schemas yet, so these are the raw sources
the gates read until they do — the gate definitions do not change when
the source moves behind 35's JSON.

```
cj01  slots=2  lserver=200 tserver=200 wserver_rpc=1 load=0.10 nproc=16
cj06  slots=12 lserver=200 tserver=200 wserver_rpc=1 load=1.91 nproc=16
cj07  slots=2  lserver=200 tserver=200 wserver_rpc=1 load=0.35 nproc=16
cj10  slots=1  lserver=200 tserver=200 wserver_rpc=1 load=0.72 nproc=16
c01   slots=0  lserver=200 tserver=200 wserver_rpc=1 load=0.34 nproc=32
c05   slots=0  lserver=200 tserver=200 wserver_rpc=1 load=0.42 nproc=32
c16   slots=1  lserver=200 tserver=200 wserver_rpc=1 load=0.12 nproc=16
c09   rc=255  connect :2200 timed out
c14   rc=255  timed out during banner exchange
```

### :trap: THREE PROBES THAT READ "DOWN" ON A HEALTHY BOX

First pass reported `slots=0 tserver=404 wserver=000` fleet-wide. All
three were the probe, not the box:

| probe | said | truth | why |
|---|---|---|---|
| `pgrep -xc copilot` | 0 | this very session was running | node sets `comm=MainThread`; match argv `/copilot-linux-x64/copilot ` |
| `curl :11435/` | 404 | tserver healthy | no route at `/`; `/token/ado` → 200 |
| `curl :47390/health` | 000 | wserver up | it is **line-delimited JSON-RPC over raw TCP**, not HTTP (curl: "HTTP/0.9 not allowed"); ask `tools/list` via `nc` |

POSITIVE CONTROL for each: run on the driver box (cj01), where the
listener was visible in `ss -ltnp` and the session was known to exist.

### :trap: PROCESS COUNT IS NOT SLOT COUNT

cj06 `slots=12` against 6 tmux sessions: 7 of the processes have
`ppid=1, tty=?` (detached subagent / tool children). A slot is a tmux
session under plan 34's grammar (`<box>+<repo>+<plan>+<wi>`), so the
gate reads `tmux ls`, never `pgrep`.

### Gates (integer comparison; refuse otherwise — orchestration-shape.md)

| resource | read | gate | refuse when |
|---|---|---|---|
| reach | ssh `<box>wsl true` rc | rc == 0 | rc != 0 (c09, c14 today) — unplaceable, per-box row |
| CLI slot | `tmux ls` count (34 grammar) | `used < 5` | `used >= 5` (34-I1 may weight by model) |
| lserver | `:11434/health` 200 + in-flight opus reqs (35) | `inflight < 6` | 429 ceiling 33-F5; until 35 ships: slots×1 as proxy |
| tserver | `:11435/token/ado` 200 | == 200 | any other — unit cannot push (§2) |
| wserver | `tools/list` result on :47390 | present AND `excel_units_on_box == 0` | a second Excel unit — ONE Excel per box |
| CPU/MEM | loadavg / nproc | not gated | never binding (33 resource table) |

Only units that declare `needs: excel` read the wserver gate.

### Islands = affinity, not a hard gate

Membership (`bin/fleet-ips.json` → `.regions[].islands`, MEASURED, never
inferred): **main 18** (helix, cj00–cj11, c09–c13), **odsp 10** (c00–c08,
c17), **sydney 3** (c14–c16). Cross-island dials go through that
island's sea observer and share its `MaxStartups`. Rule: place a unit's
dependents on the SAME island as the unit where a gate admits it; spill
cross-island only when the home island has no admitting box, and cap
cross-island placements per wave at the observer's budget (1 dial per
unit, via the mux socket — plan 28 3.1).

---

## 4. The registry — git JSONL is the record, the room is the doorbell (item 1.4)

MEASURED 2026-09-26, 5 writer boxes spanning all three islands, against
a scratch ADO repo (created, used, deleted → TF401019 on GET).

### Option G — `orch/registry.jsonl` in git, `merge=union`, real ADO remote

5 boxes (cj01 cj07 cj10 c01 c16) × 4 concurrent appends, each
`commit → push`, on reject `pull --rebase` and retry:

```
rows=20 unique=20 valid_json=20 conflict_markers=0 commits=21 (seed+20)
per box 4/4 landed.  push latency: uncontended ~0.8-1.9 s;
first-wave collisions: tries=3..14, worst 21.5 s (c01), none lost
```

**NEGATIVE CONTROL** — same remote, `.gitattributes` removed, 5 boxes ×2:
4/5 boxes `REBASE_FAIL … UU orch/registry.jsonl`; only cj07 landed.
§1's `merge=union` result holds on a real ADO remote, not only on a bare
local one.

### Option H — one file on a hub box (cj01), `ssh hub flock … tee -a`

5 boxes × 20 appends:

```
cj07 p50= 259ms max= 349   (main, same island as hub)
cj10 p50= 259ms max= 307   (main)
c01  p50=2059ms max=2272   (odsp  -> via sea observer)
c05  p50=2069ms max=2178   (odsp)
c16  p50=3487ms max=3929   (sydney)
rows=100 unique=100 valid=all
```

It is 4–8x faster and lossless, but it has three costs git does not.
The hub is a single point of failure: its record dies with its distro.
It is not in history, so resume (G3) cannot read a dead unit's past from
any box. Every cross-island write also spends one dial on the sea
observer's `MaxStartups`, which is the budget §3 rations.

### RULING — ONE source of truth, split by what each thing is FOR

- **The record of STATE = option G**, `orch/registry.jsonl` + union, in
  the plan's own repo. One row per unit **lifecycle event**
  (`dispatched|started|hitl|exited|done`, a handful per unit over hours)
  — never progress chatter. At that rate, G's worst case of 21 s is
  irrelevant, and it is the only option that outlives any box and that
  resume can read from anywhere. State is DERIVED (`sort -u` by unit,
  last event wins), never stored (§1 rule 2).
- **The room (plan 36) is NOTIFICATION, not state.** It may say
  "unit X hit HITL", but the orchestrator acts on the registry row. With
  that split nothing is recorded in two places, so the two cannot
  disagree. It holds whichever transport 36.1 picks. H's numbers above
  are handed to 36.1 as a measured input, since H is 36's option (a).
- Reversible: the registry is one file behind one reader function; moving
  it later means changing that reader.

### SUPERSEDED 2026-09-26 (plan 37 Phase 3) — registry is option H

The user asked why master carried `orch: 37.dispatch.toy.u3 exited on
c01`-style commits.  Counted: 12 of 15 `orch:` commits were lifecycle rows.
State that churns per event does not belong in history — the room already
sits in `/var` on the hub and is never checked in.  The registry now lives
beside it, in its own folder (the old repo `orch/` moved to `/var/lib/orch/`): `/var/lib/orch/registry.jsonl` on the room hub
(`ORCH_REGISTRY` overrides), appended under `flock` over room.py's own
ssh mux (37-F13: 100/100 rows).  The hub-as-single-point-of-failure cost
is the room's own, which the fleet already accepts; resume reads the hub
from any box.  Git keeps only the plan and unit files (the WORK).

## §5 Build — `fleet.py dispatch` (plan 37 Phase 2), MEASURED 2026-09-26

```
fleet.py dispatch --plan P --boxes a,b,c --dry     # split+gate+place, writes nothing
fleet.py dispatch --plan P --boxes a,b,c --watch   # route, then drive every unit to done
fleet.py dispatch --plan P --status                # DERIVED parent [N/M] from origin/master
```

- Unit file `<plan>.uN.org.txt` per open `* Phase`; parent gets a `:UNIT:`
  link.  Per-Phase `:DEPS: 1,2` holds a unit until deps are `done`;
  `:needs: excel` enables the wserver gate.
- Registry = hub file `/var/lib/orch/registry.jsonl` (Phase 3;
  was git+union): dispatched / exited / resumed / hitl / done, one flock'd
  append per event, no commit; state = last row by ts.
  Room (36) gets a post per event — notification only.
- Watch = one ssh stream per unit: `inotifywait` on the session's
  events.jsonl + `tail --pid` on its CLI.  No poll; backoff only rate-limits
  resumes (30 s doubling, cap 1800 s).

Test 2.3: toy 3-unit plan on cj06+cj07 (main) and c01 (odsp); u2 killed 1 s
into its first tool call -> exited -> resumed (same sid) -> done; parent
[3/3] rc=0; 0 slots left.

### :trap: four ways the watcher / resume lies
| # | symptom | cause | fix |
|---|---|---|---|
| F14 | resumed unit sits idle forever | `copilot --resume=SID` with no `-i` restores the transcript and waits for a human | `slot start` resumes with `-i continue` |
| F15 | fresh unit never writes events.jsonl | folder-trust dialog in an untrusted cwd | dispatch only into `/workspace/cluster` (trusted) |
| F16 | live unit reported EXITED | pid match on `copilot-linux-x64/copilot`; some boxes run it as `copilot` | match `(--session-id \|--resume=)SID` |
| F17 | unit commit authored `root` | box checkout has no user.email | unit template names the identity |
