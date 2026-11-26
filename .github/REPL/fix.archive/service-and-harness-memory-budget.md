# The service and harness layers are cheap. The build is not.

MEASURED 2026-09-13 across helix and c02, via `recipes.sh svcmem` and
`recipes.sh capacity`. Companion to
[`wsl-and-container-share-one-memory-pool.md`](wsl-and-container-share-one-memory-pool.md),
which establishes the 62 GB ceiling this spends against.

## What the three services actually cost

```
BOX    LSERVER  WWWROOTSDX  API_SERVER
helix  315 MB   off         563 MB*
c02u   228 MB   72 MB       474 MB
```

`*` = found only inside the container (see "the star" below).

**c02 runs all three for 774 MB against a 62 GB distro -- 1.2%.** Stage 2
(service) and stage 3 (harness) together are a rounding error on the box.
The answer to "can this box host the fleet's services" is not close enough
to require arithmetic.

## The thing that DOES spend memory is the build

MEASURED on c02 during `yarn build:ci`, top of `ps -eo rss`:

```
1051780 KB  tsc -p agents/excel-agent/tsconfig.json
 648828 KB  tsc -p modules/api/tsconfig.json
 507684 KB  tsc -p modules/core/tsconfig.json
 465760 KB  tsc -p modules/excel-formula-translation/...
 445368 KB  tsc -p agents/notebooks-cowork-agent/...
 425220 KB  tsc -p modules/orchestrator/...
 337484 KB  tsc -p modules/excel-headless/...
 240960 KB  tsc -p modules/message-protocol/...
```

Eight concurrent `tsc` processes, one at **1,051 MB**, ~4 GB in flight --
**5x the steady-state cost of all three services combined**, and it is
transient, which is worse: a cap sized on the idle reading kills the build.

The order of magnitude to carry: services ~0.8 GB steady, build ~4 GB
peak, Excel sessions 0.34 GB each (Windows-side, different pool -- see
below), against 62 GB.

## Excel is NOT in this budget

One Excel session is **0.34 GB including its WebView2 pane** (1 EXCEL.EXE
plus ~6.9 msedgewebview2 processes; 60 sessions produced 414 webviews) --
measured over a 60-pane soak in the wwwrootsdx REPL, not here:
`research/wwwrootsdx/.github/REPL/fix.archive/concurrency-ceiling-and-the-inherited-cap.md:187`

That spends the **Windows** half of the 128 GB, not the WSL 62 GB. The
fleet can afford services AND panes precisely because they draw on
different pools. Do not add 0.34 GB/session into a distro total.

:trap: **the number was already measured -- I started building a bench to
re-derive it.** An `excel-mem-curve.sh` was written and deleted before it
ever ran. Sixty samples already existed one REPL away. CHECK THE ARCHIVE
BEFORE INSTRUMENTING; the same doc records its own earlier 0.42 GB/session
figure being retired for having been extrapolated at N=43.

## Three corrections the svcmem probe needed

Each produced a confident wrong table first.

**1. Sum the process group, not the port's owner.** lserver runs
`tsx --watch`: a supervisor plus children. The pid holding `:11434` was
111 MB while the service cost 228 MB -- keying off the listener
understates it 2x. A port tells you a service is up, never what it costs.

**2. Match both layouts.** lserver is `/workspace/lserver` on the fleet
but `/mnt/c/wam/L-server` on helix. The single-path grep printed a bare
`-` for helix, which is indistinguishable from "not running" -- on a box
that was serving `:11434` the whole time.

**3. `grep -v grep` is load-bearing.** Without it the probe matches its
own `bash -c` and `grep` argv. That is how "helix runs 2 of them" was
first measured; helix runs one.

## THE STAR: container visibility is NOT uniform across the fleet

The fourth correction is the one that matters beyond this probe.

```
              host ps sees app.js    docker exec sees it
helix                 0                      1
c02                   1                      1
```

Same image, same `PidMode` (both default, both isolated), opposite
results. MEASURED cause:

```
helix  pgrep dockerd = 0   <- yet `docker ps` works
c02    pgrep dockerd = 1
```

**helix has no local dockerd.** Its containers live in a separate Docker
Desktop VM with its own pid namespace and its own memory. c02 runs dockerd
inside the distro, so there the container shares both. So:

- on **c02**, a container's memory DOES come out of the distro's 62 GB;
- on **helix**, it does NOT -- it is a different VM's budget entirely.

A host-only probe therefore reported `api_server=off` on helix while it
was running at **563 MB**. `ss` cannot rescue this either: `*:6010` is a
published port and resolves to no pid at all, even as root.

`recipes.sh svcmem` now tries the host, then falls back to `docker exec`,
and marks a container-only value with a trailing `*` -- because that
value must NOT be added into a distro total when dockerd is remote.

:hard-rule: **"container processes are visible to the host" is a property
of the BOX, not of containers.** It was true on the box I checked first
and false on the next one. Any probe that reads container state from the
distro must prove that assumption per box or carry a fallback.

## Not measured

- Peak RSS of a full `yarn build:ci` (the 8-process snapshot is a sample,
  not a max) -- the prerequisite for choosing any `-m` cap.
- Whether these WSL builds return freed memory to Windows
  (`autoMemoryReclaim`).
