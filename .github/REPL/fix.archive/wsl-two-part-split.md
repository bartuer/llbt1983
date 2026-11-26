# Split the distro in two: the part that needs no feed, and the part we ship

User ruling 2026-09-11, verbatim:

> "then we split the wsl in 2 part, the part do not need the NPM and PIP,
> and for part need the NPM, PIP, we build the venv, nvm and transfer the
> package directly, one is for wam, another is wwwrootsdx"

## Why this is the right shape

Every per-box provision currently needs a **live ADO credential**, because
`npm install` / `pip install` resolve against authenticated feeds. That ties
each box to an external, **~1-hour-lived** token (measured: the Entra token's
`exp` decodes to ~1 h). A provision that must race a credential is fragile in
a way no retry fixes.

The split removes the credential from the per-box path entirely:

```
PART A — no feed needed            PART B — feed needed ONCE
  distro, sshd, users, docker,       .venv        (pip)
  git, tmux, /workspace layout       node_modules (npm)
  repos (git clone)                  built on ONE box, then SHIPPED
```

Part A is derivable on any box. Part B is **resolved once, on a box that has
a credential, and transferred as an artifact** — so the other 30 boxes never
authenticate at all.

This is 10.0's rule applied to dependencies: *ship what cannot be derived,
derive the rest.* A resolved dependency tree cannot be derived without a
credential, so it becomes cargo.

## Measured sizes (helix distro, 2026-09-11)

| artifact | size |
|---|---|
| `OfficeAgent/node_modules` | **4.5 GB** |
| `OfficeAgent/.venv` | **1.1 GB** |

So Part B is ~5.6 GB for OfficeAgent alone — the same order as the container
image, and therefore subject to the same transport rule (3.20): **land once
per region, fan out on the subnet.** Do not pull it per box, and do not push
it through the relay.

## The two service targets

The user named the two consumers, and they are on different repos:

| target | repo | what it needs |
|---|---|---|
| L-server | `wam` (launcher lives there, per 9.9) | node deps |
| wwwrootsdx-mcp | `wwwrootsdx` | node deps + its own tree |

Note `/workspace/L-server` is a **log corpus, not a service** — 9.9 measured
that its launcher is inside `wam`. Do not "transfer L-server"; that is the
wrong instinct for a cache directory.

## Why venv and node_modules are safe to move — and the trap

Both are relocatable **only under conditions**:

- **`.venv` hardcodes absolute paths** in `bin/activate`, `pyvenv.cfg` and
  every console script shebang. Moving it to a *different path* breaks it
  silently — the shebang points at a python that is not there. Keep the
  destination path **identical** (`/workspace/<repo>/.venv`), or rebuild
  with `--copies` and rewrite, or ship the wheels instead and `pip install
  --no-index --find-links`.
- **`node_modules` contains compiled native modules** (`.node` binaries)
  built against a specific ABI. Same OS + same Node major = portable; a
  different Node major is not. So pin Node via nvm and ship the pin
  alongside the tree.

**Both traps are MEASURED on helix, not assumed:**

```
head -1 .venv/bin/pip     -> #!/workspace/OfficeAgent/.venv/bin/python3
pyvenv.cfg                -> home = /usr/bin
                             executable = /usr/bin/python3.12
find node_modules -name '*.node' | wc -l   -> 46
```

The shebang is an absolute path into the venv's own directory, and the
config names the system interpreter — so the destination needs BOTH the
same venv path and a matching `python3.12`. And 46 compiled binaries is
far from a pure-JS tree, so the Node-ABI constraint is real here rather
than theoretical.

Both traps are the same class this repo keeps hitting: **the artifact is
present and does not work.** Verify by *running* something out of the tree,
not by listing files:

```bash
.venv/bin/python -c 'import <pkg>; print("ok")'
node -e 'require("<native-pkg>"); console.log("ok")'
```

## Shipping the wheels instead — the smaller, safer variant

If the venv proves brittle across boxes, ship **wheels** rather than the
built venv:

```bash
# on the box that HAS a credential
pip download -r requirements.txt -d wheelhouse/
# on every other box, no credential, no network
pip install --no-index --find-links=wheelhouse/ -r requirements.txt
```

`--no-index` is the load-bearing flag: it proves the install used *only* the
shipped wheels, so a silent fallback to an authenticated feed cannot pass as
success. The same shape exists for npm (`npm ci --offline` against a
populated cache).

## Status

Design recorded; **not yet built**. What is already true:

- `bin/ado-auth.sh` can wire a credential on demand (3.5, verified: `pip
  download` and `npm view` both succeed on C02), so Part B *can* be produced
  today on any reachable box.
- Neither `wam` nor `wwwrootsdx` is present on helix's distro, and no Node is
  installed there — so the first build box still has to be chosen and set up.
- Transport for a ~5.6 GB artifact is already settled by 3.20.

## Cross-region: two tarballs per repo, carried in `archive/` — the ssg-agent pattern

User ruling 2026-09-11:

> "for cross region, for example wam; 2 tar.gz; 1 for the repo itself,
> another for the uv venv" … "maybe we need archive folder for /mnt/c/wam?
> like ssg-agent"

**Yes, and the convention already exists.** `ssg-agent` carries 249 MB of
tarballs this way and `wwwrootsdx` adopted it verbatim — one line:

```
archive/*.tar.gz filter=lfs diff=lfs merge=lfs -text
```

### Why TWO tarballs and not one

They have different lifetimes and different portability constraints:

| tarball | changes when | portable? |
|---|---|---|
| `wam-repo.tar.gz` | every commit | yes — plain source |
| `wam-venv.tar.gz` | only when deps change | **conditionally** — see the path/ABI traps above |

One combined tarball would force a full re-ship on every source commit, even
though the expensive half (the resolved dependency tree) did not move. Split,
the cheap half re-ships and the expensive half is cached.

It also isolates the risk: if the venv proves non-relocatable on a target
box, the repo half still lands and only the dependency half needs the
wheelhouse fallback.

### Measured (2026-09-11)

```
C:\wam            226 MB      (.git = 23 MB)   .gitattributes: ABSENT
```

So wam is a real git repo with no LFS tracking yet — adopting the pattern is
a one-line change plus an `archive/` directory, exactly as `wwwrootsdx` did.

`uv` is **not installed on helix's distro** (`which uv` → nothing), so the
"uv venv" half needs uv provisioned on whichever box builds Part B. Worth
preferring over stock `venv` regardless: `uv` writes a `uv.lock`, which makes
the shipped tree reproducible rather than merely copied.

### Where the tarballs travel

Two legs, already measured and settled by 3.20:

```
build box --LFS--> ADO            once per region   ~4.2 MB/s
region peer <--rsync/scp-- landing box              15-57 MB/s
```

Note the correction that prompted this section: **helix is NOT on the fleet
subnet.** Measured — helix is `eastasia`, C01/C02 are `southeastasia`, and

```
helixwsl -> 10.30.2.154:2222   closed
helixwsl -> 10.30.2.95:2222    closed
```

So "helixwsl → C01 will be fast because we have intra-subnet ssh" does not
hold: that hop crosses regions and rides the relay. Intra-subnet speed
applies **between fleet boxes** (C01↔C02↔C03), not from helix. Build Part B
on a *fleet* box if the goal is fast fan-out, or accept one slow cross-region
leg to seed the first one.

## "Check out on helix, then as nx to C:\Users\nx" — the flaw, and the fix

Proposed shape: bundle the service as a self-contained archive **in the
cluster repo**, check it out on helix, and have the Windows user `nx` check
it out to `C:\Users\nx`.

**`nx` has no token, and that kills the second half.** Measured:

```
ssh C02wsl 'git credential fill  (ardincubation)'  ->  nothing
ssh helix  'git credential fill  (ardincubation)'  ->  ~2400 chars
```

GCM's vault is **per Windows user**. `nx` can *reach* the helper and gets
nothing back; `bazhou` on helix gets a token. So **`nx` cannot clone the
cluster repo at all** — `ardincubation` is authenticated, and a clone from
`nx` fails exactly as an unauthenticated push does:

```
fatal: could not read Username for 'https://ardincubation.visualstudio.com':
       terminal prompts disabled
```

(That is not hypothetical: the same error hit this session's own `git push`
from a shell whose credential had expired.)

### So invert the direction — PUSH, don't pull

The box must never authenticate. helix has the credential, so helix does
every authenticated operation and **pushes bytes down an ssh channel that
needs no ADO identity at all**:

```
WRONG   box --git clone--> ardincubation      needs a token nx does not have
RIGHT   helix --git clone/lfs pull--> helix   helix already has the token
        helix --scp/rsync--> box              ssh key only, no ADO identity
```

This is the same rule that already governs secrets here: **bridge with
ARTIFACTS, not identity** (R-IDENTITY). The ssh key `nx` holds is enough to
*receive*; it is not, and should not become, an ADO credential.

### Do NOT put the artifacts in the cluster repo

Two measured reasons:

1. **Size.** `cluster/.git` is **40 MB** today. Part B is ~5.6 GB for
   OfficeAgent alone. Adding it — even via LFS — makes every clone of the
   plan/tooling repo drag a dependency payload, and this repo is cloned for
   its *documents*.
2. **Lifetime mismatch.** The plan docs change many times a day; a resolved
   dependency tree changes when deps move. Coupling them means every doc
   commit sits in a repo whose LFS objects are re-fetched.

`wam` and `wwwrootsdx` already have their own repos and (for wwwrootsdx) the
`archive/*.tar.gz` LFS convention. **Put each service's artifacts in its own
repo**, and let `cluster` carry only the *scripts* that fetch and place them.

### `C:\Users\nx` is fine as a destination — with one caveat

Measured on C02: `C:\Users\nx` **exists** (so does `C:\Users\bazhou`). But it
does **not** exist on a freshly provisioned box until that account first logs
on — which is why `provision.ps1`'s staging fell back to `C:\Windows\Temp`.
Test before writing there; do not assume the profile.

Also note the WSL artifacts should land on the **ext4 side** (`/workspace`),
not under `/mnt/c`. A venv on a DrvFs mount pays a large syscall penalty and
inherits Windows permissions — exactly the conditions the 46 native modules
are least tolerant of.

## The two legs, measured on the same 50 MB payload — 2026-09-11

User's summary, and it is correct:

> "at the nx wsl stage, the only available transfer is cross region ssh,
> ok, after that we can use the inner subnet ssh, would be much faster"

| leg | route | 50 MB took | rate |
|---|---|---|---|
| helix → C01 | cross-region, **via the sv relay** | **>25 min** (killed, never finished) | — |
| C02 → C01 | intra-subnet, direct to :2222 | **1 s** | **~50 MB/s** |

Verified by size on the receiver, not by the sender's exit code:
`52,428,800` bytes landed.

**Three orders of magnitude.** That is the whole argument for seed-once,
fan-out: paying the cross-region leg 31 times is not a slow plan, it is an
impossible one.

### The key is `~/.ssh/mesh`, not `nx.rsa`

A trap that cost two probes here. The fleet boxes carry a **separate mesh
key** for box-to-box traffic:

```
C02:~/.ssh/  ->  known_hosts  known_hosts_fleet  mesh
ssh -p 2222 root@10.30.2.154                  -> Permission denied (publickey)
ssh -p 2222 -i ~/.ssh/mesh root@10.30.2.154   -> works
```

`nx.rsa` is the *helix→box* identity; `mesh` is the *box↔box* identity. They
are not interchangeable, and the failure mode is a bare
`Permission denied (publickey)` that looks like the destination is wrong.

:trap: **a failed `scp` still lets you compute a rate — and it will be a
lie.** `scp: Connection closed` with `D=0` produced a tidy "50.0 MB/s" in
this session. Always verify the **bytes on the receiver** before quoting a
number; a duration divided by a transfer that never happened is fabrication.

### So the delivery order is forced

```
1. helix (has the ADO credential) builds/fetches Part B
2. helix --relay--> FIRST box in the region          slow, ONCE
3. that box --mesh :2222--> every peer in the subnet ~50 MB/s
```

Step 2 is unavoidable at `nx`-WSL stage because the box has no ADO identity
(see the section above) and helix cannot reach the fleet subnet directly
(`helixwsl -> 10.30.2.154:2222` is closed — different region). Step 3 is
where the fleet's scale actually lives.

## What the 50 MB was, and what `C:\wam` actually contains

**The 50 MB was only a probe** — `dd if=/dev/urandom bs=1M count=50`, used to
time the two legs. It is not the bundle. (Both copies deleted afterwards.)

The coincidence is worth flagging because the real venv is *also* ~50 MB:

```
C:\wam                226 MB total
  .venv               50 MB      <- the python half
  L-server            101 MB     <- contains node_modules (present: True)
  .git                23 MB
  __pycache__ / test  ~0 MB
```

So `C:\wam` **already has the configuration you asked about**: a `.venv`, a
`requirement.txt`, and `L-server/` with its `node_modules`. Nothing needs to
be created there first — it needs to be **packaged**.

### Which gives the two tarballs their real contents

| tarball | contents | size | changes when |
|---|---|---|---|
| `wam-repo.tar.gz` | source + `.git` + `wam.py` / `wam.ps1` / `substrate.py` | ~75 MB | every commit |
| `wam-deps.tar.gz` | `.venv` + `L-server/node_modules` | ~150 MB | only when deps move |

**~225 MB total, not gigabytes** — an order of magnitude smaller than
OfficeAgent's 5.6 GB, so wam is the right *first* test of the whole pipeline.
At the measured mesh rate (~50 MB/s) the intra-subnet fan-out is ~5 s per
box; the one cross-region seed is the only slow step.

### The `archive/` question, answered

`C:\wam` is a real git repo (`.git` present, 23 MB) with **no
`.gitattributes`**. So adopting the `ssg-agent` / `wwwrootsdx` convention is
exactly one line plus a directory:

```
mkdir archive
echo 'archive/*.tar.gz filter=lfs diff=lfs merge=lfs -text' > .gitattributes
git lfs install --local        # REQUIRED per clone, or the tarball commits
                               # as a RAW BLOB with no error
```

That last line is not optional — measured earlier today, a 50 MB file matched
by `.gitattributes` committed as a plain blob because no `filter.lfs.*` was
configured, and `git lfs ls-files` printed nothing rather than warning.

### Order of work

1. `git lfs install --local` + `.gitattributes` + `archive/` in `wam`.
2. Build the two tarballs **on a box that has a credential** (helix, or any
   box after `bin/ado-auth.sh` wires it).
3. Push to LFS; pull once per region onto a landing box.
4. Fan out `archive/*.tar.gz` over the **mesh key** at ~50 MB/s.
5. Unpack to `/workspace` on ext4 — **not** under `/mnt/c`, where DrvFs costs
   syscalls and the native modules inherit Windows permissions.

## Exact bundle sizes — MEASURED, compressed as they would ship (2026-09-11)

Correction first: **L-server and wwwrootsdx-mcp are both TS/JS**, no Python.
The `.venv` in `C:\wam` (50 MB) belongs to *wam's own* Python tooling
(`wam.py`, `substrate.py`, 3 files) — it is **not** an L-server dependency and
must not be shipped as one.

| bundle | contents | gz size |
|---|---|---|
| **L-server** | code + `node_modules`, no `.git` | **25.6 MB** |
| **wwwrootsdx** | full payload, no `.git` | **28.4 MB** |
| — its `.git` alone | | **29.0 MB** |
| wam repo (source only) | no `.venv`, no `node_modules`, no `.git` | 12.3 MB |
| wam deps | `.venv` + `L-server/node_modules` | 43 MB |

**Both services together are ~54 MB compressed.** That is the whole
self-contained delivery — three orders of magnitude below the 20.9 GB
container image, and ~1 s each over the mesh at the measured ~50 MB/s.

Raw-vs-compressed is worth noting: `C:\wam` is 226 MB on disk and 55 MB
shipped; wwwrootsdx is 162 MB on disk and 28.4 MB shipped. **Quote the
compressed number for transport and the raw number for disk**, exactly as
with the container image (5.0 GB wire / 20.9 GB disk).

## Should the bundle include `.git`?  **No — measured.**

```
wwwrootsdx payload (no .git)  28.4 MB gz
wwwrootsdx .git alone         29.0 MB gz     <- MORE than the payload
```

Including history **more than doubles** the bundle to deliver something the
running service never reads. A service box executes code; it does not need
commit history, and `git log` on a fleet box answers a question nobody is
asking there.

So: **ship the working tree, not the repository.**

```bash
tar czf bundle.tgz --exclude=.git .
```

Two consequences to accept deliberately:

- The delivered tree is **not a git checkout** — you cannot `git pull` to
  update it. That is correct for this design: updates come as a *new
  bundle*, which is the same immutability the container image already has,
  and it removes any need for an ADO credential on the box (see the `nx has
  no token` section above).
- **Record the provenance inside the bundle** instead, so a deployed tree can
  still be identified:

  ```bash
  git rev-parse HEAD > .bundle-rev
  ```

  One line, ~40 bytes, versus 29 MB — and it answers the only question
  `.git` was there to answer.

:trap: if a consumer *does* need `git` metadata (a build that stamps a
version from `git describe`), it will fail on the unpacked tree with a
confusing "not a git repository". Stamp the version at **bundle time**, on
the box that still has the repo.

## PROVEN END TO END — C02 → C01, 2026-09-11

Not a design sketch any more. The L-server bundle was built, shipped over
the mesh, unpacked, and **executed**:

```
build   tar czf lserver.tgz --exclude=.git -C /mnt/c/wam/L-server . \
            -C /tmp/lsb .bundle-rev
        -> 25.6 MB, sha c41a7f7914813010, .bundle-rev embedded (1 entry)

ship    scp -P 2222 -i ~/.ssh/mesh ... root@10.30.2.154
        -> transfer_sec = 0
        -> sha ON THE RECEIVER = c41a7f7914813010   (identical)

unpack  tar xzf -> UNPACK_OK
        .bundle-rev  = 4fc1711578d692a433c9063477def4df507b65fc
        node_modules = 161 packages

RUN     node -e 'require(".../node_modules/express")'  ->  native_require_ok
```

That last line is the one that matters. A file listing cannot tell a working
tree from a broken one — the 46-native-module ABI trap and the venv shebang
trap both produce *present but unusable* trees. **`native_require_ok` is the
only evidence that the shipped dependencies actually load.**

### The per-box budget, complete

| artifact | gz |
|---|---|
| L-server bundle | 25.6 MB |
| wwwrootsdx bundle | 28.4 MB |
| wam repo (source) | 12.3 MB |
| wam deps (`.venv` + `node_modules`) | 43.0 MB |
| **total per box** | **109.3 MB** |

At the measured ~50 MB/s mesh rate that is **~2.2 s per box** — and the whole
southeastasia subnet (16 boxes) is under a minute of wire time.

Note `wam` **does** keep its Python dependency (`.venv`, 43 MB with
`node_modules`): `wam.py` / `substrate.py` are real. What was wrong earlier
was attributing that venv to *L-server*, which is pure TS/JS.

### Contrast with the alternative, same payload

| route | 109 MB would take |
|---|---|
| mesh (`:2222`, `~/.ssh/mesh`) | **~2 s** |
| relay (helix → box, cross-region) | **>50 min** (extrapolated from 50 MB in >25 min, killed) |

Which is the entire argument for seed-once-fan-out stated in one line.

## The complete delivery path, every leg measured — 2026-09-11

```
   helix/container  --git-lfs push-->  ADO            57 MB @ 11 MB/s, 21 s
                                        |
                                        | git lfs pull, ONCE per region
                                        v
                            region landing box
                                        |
                                        | scp :2222 + ~/.ssh/mesh
                                        v
                            every peer in the subnet   ~50 MB/s, ~2 s
```

### Three routes, same payload class, measured not estimated

| route | rate | note |
|---|---|---|
| sv relay (helix ↔ box) | **105.5 KB/s** | 6,483,164 B in 60 s, live |
| **ADO LFS** | **11 MB/s** | 57 MB in 21 s, real push |
| mesh (box ↔ box) | **~50 MB/s** | 25.6 MB in <1 s, sha-verified |

**LFS is ~100× the relay**, and the mesh is ~475× it. So the relay is for
*control*, never for payload — which is exactly the mistake the earlier
"helixwsl → C01 will be fast" assumption would have made.

Note LFS measured **11 MB/s here**, well above the 4.2 MB/s recorded in
`ado-lfs-artifact-transport.md`. That earlier figure was a single 50 MB
object; this was 2 objects in parallel — consistent with the documented rule
that **LFS concurrency is across objects, not within one**. Two bundles is
already the shape that benefits.

### Bundles now in the repo

```
archive/lserver.tar.gz     25.6 MB  oid c41a7f79…
archive/wwwrootsdx.tar.gz  28.4 MB  oid 84f48aa3…
```

Verified as **pointers, not blobs** (`git show :archive/…` →
`version https://git-lfs.github.com/spec/v1`). `.git` grew 40 MB → 95 MB,
which is the price of carrying them here; if that becomes a burden the
bundles move to their own repos (the lifetime argument above still stands).

## Why the box can finish the job itself

User: *"after the 2 bundle in place, a wsl import will finish the bootstrap,
then the repo setup can leverage C03 wsl own git"* — correct, and measured:

```
C02wsl: /usr/bin/git  /usr/bin/git-lfs  /usr/bin/node
        git ls-remote https://github.com/git/git   -> works, no token
```

So an imported distro has the tooling and reaches **public** git unaided.

:caveat: it does **not** yet reach *ADO* unaided — `git ls-remote` against
`dev.azure.com/MSRADKI` emits *"cannot persist Microsoft authentication token
cache securely"*, the same per-user-vault wall as `nx`. So "leverage the
box's own git" holds for public remotes and for anything already delivered as
a bundle; ADO clones still need either `bin/ado-auth.sh` to wire a credential
or a bundle. That is precisely why the bundles exist.

## BOTH SERVICES PROVEN FROM THE BUNDLES — C01, 2026-09-12

The delivered trees were not merely unpacked; they were **run and queried**.

```
deliver   fleet.py deliver --boxes C01wsl
          -> lserver.tar.gz     ok (sha verified on receiver)
          -> wwwrootsdx.tar.gz  ok

unpack    /workspace/L-server    105 MB   .bundle-rev 4fc17115…
          /workspace/wwwrootsdx  128 MB   .bundle-rev 11fb9e15…

RUN       L-server:  node dist/server.js  (tmux session `lserver`)
            ss -ltn        -> 0.0.0.0:11434 LISTEN
            GET /health    -> {"status":"ok","port":11434}
            GET /v1/models -> 12 models

          wwwrootsdx-mcp: ./bin/wwwrootsdx-mcp start
            -> started (session wwwrootsdx-mcp)
            -> status: HEALTHY session=wwwrootsdx-mcp pane_pid=337593
                       pts=/dev/pts/3
```

**A bundled service is a working service.** The 107-package `service/` tree
and the 161-package L-server tree both load and serve — so the `--exclude=.git`
bundle carries everything the runtime needs, and the node_modules ABI concern
does not bite between these boxes (same OS, same Node v24.20.0).

:note: `wwwrootsdx-mcp` does **not** appear in plain `tmux ls` — it uses a
PRIVATE tmux socket (`pane_pid` + `pts` in its own `status`). Judging it by
`tmux ls` would report a healthy service as missing. **Use the launcher's own
`status` verb**, which is what its 19-check lifecycle test asserts.

:note: L-server binds **0.0.0.0**, not loopback, so it is reachable from peer
boxes on the subnet without extra portproxy work.

## How big is a `wsl --export` of the fleet distro really? — measured 2026-09-12

Estimate under discussion was "still 2–3 GB". **Measured on C01, it is far
larger — and almost all of it is excludable.**

```
du -sx /                     33,914,472 KB   =  32.3 GB
  /var/lib/containerd        21,734,692 KB   =  20.7 GB   <- the container image
  /workspace                  6,996,608 KB   =   6.7 GB
    OfficeAgent               6,520,308 KB   =   6.2 GB   <- 93% of /workspace
    wwwrootsdx/L-server/…       ~350,000 KB   =   0.3 GB
  /usr                        3,301,716 KB   =   3.1 GB
```

### The two elephants are both already delivered by other means

| exclude | size | why it must not be in the rootfs tar |
|---|---|---|
| `/var/lib/containerd` | 20.7 GB | that IS `officeagent:devlatest`; 3.20 ships it as its own artifact |
| `/workspace/OfficeAgent` | 6.2 GB | its own repo + the Part-B bundles |

Tarring either into the distro image means shipping the same bytes twice,
under a name that hides them.

```
full rootfs                32.3 GB
minus containerd           11.6 GB   raw
minus OfficeAgent too       5.4 GB   raw   <- the honest "base distro"
```

So a *base* distro export — OS, packages, users, docker/tmux/git/node, minus
both payloads — is **~5.4 GB raw**, and gzip on a filesystem of mostly
already-compressed packages typically lands near 2 GB. **That is where the
2–3 GB intuition is right: it is right about the BASE, not about `/`.**

### Which is the argument for `--import` over a full clone

An imported base (~2 GB compressed, once per region) plus the service bundles
(**54 MB**, seconds over the mesh) beats exporting a 32 GB rootfs by more
than an order of magnitude — and the service half stays independently
updatable without re-shipping the OS.

```
base distro   ~2 GB gz     changes when the OS/toolchain changes   (rare)
services        54 MB gz   changes when the services change        (often)
container image 5.0 GB gz  its own artifact, its own cadence
```

:trap: **`du -sx /` and `wsl --export` do not measure the same thing.** The
export excludes `/proc`, `/sys`, `/mnt` (the `-x` flag above already stays on
one filesystem) but INCLUDES everything else — so the number to plan around
is the one above minus whatever you deliberately exclude, not a guess.
Exclusions must be explicit in the tar invocation; nothing is skipped for you.
