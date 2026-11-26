# The container is not a second memory budget

MEASURED 2026-09-13 via `recipes.sh capacity`, all three tiers:

```
== WINDOWS (physical) ==       == WSL DISTRO ==                 == CONTAINER ==
BOX  RAM_GB                    BOX  RAM_GB  RAM_FREE            BOX  RAM_GB  RAM_FREE  CGROUP_MAX
c01  128                       c01  62      55                  c01  62      55        max
c02  128                       c02  62      56                  c02  62      56        max
c03  128                       c03  62      60                  c03  (unreachable)
c04  128                       c04  62      60                  c04  (unreachable)
```

Three facts, in the order they surprise you.

## 1. Half the box is invisible from Linux

128G physical, 62G in the distro. That is the WSL2 default of ~50% of
host RAM -- not a misconfiguration, not a leak. Anything sizing a build
off `free -g` inside WSL is sizing against half the machine.

Raising it is a **Windows-side** edit (`memory=96GB` in
`%USERPROFILE%\.wslconfig`) and needs `wsl --shutdown` to take effect,
which drops every service on the box: lserver, the mcp server, every
tmux session, the container. So it is not a cheap knob.

## 2. The container reports the SAME 62G -- because it IS the distro's

`RAM_GB=62` in the container is not a coincidence and not a second
allocation. The container is a process inside the distro, so `free`
reads the distro's meminfo. Windows, WSL and every container share ONE
ceiling.

The trap: reading `62` in the container and `62` in the distro and
concluding there are 124G. There are 62.

## 3. `memory.max = max` -- the containers are UNCAPPED

This is the one that bites at scale. The cgroup has no limit of its
own, so N containers are not `62/N` each -- they are N processes
competing for one unpartitioned 62G, first-come-first-served.

Consequences:

- A single runaway container can exhaust the whole distro.
- The kernel OOM killer then picks a victim **by its own heuristics**,
  which need NOT be the greedy container. On c01/c02 the plausible
  casualties are `lserver` and the mcp server -- both of which live in
  the distro, OUTSIDE any container. The symptom (a dead service) is
  one tier away from the cause (a container that grew).

MEASURED: `bin/container-up.sh:68` passes no `-m` and no `--memory`.
The `max` is therefore our default, not the image's.

## Bounding it is cheap; raising the total is not

Per-container caps are a container-layer knob:

```
docker run -m 8g --memory-swap 8g ...
```

No `wsl --shutdown`, no service loss -- unlike part 1. So if container
count grows, cap the containers; do not reach for `.wslconfig` first.

:trap: **do not pick that number by guessing.** The OfficeAgent
`yarn build:ci` is multi-GB of node heap and is exactly what a too-low
cap kills -- and it dies as an opaque OOM mid-build, which reads like a
toolchain fault, not a limit. Measure the build's peak
(`docker stats --no-stream`, or `memory.peak` in the cgroup) BEFORE
setting a ceiling. That is why this file records the finding and
`container-up.sh` still ships uncapped.

## Not measured

- Whether these builds return freed memory to Windows
  (`autoMemoryReclaim` in `.wslconfig`).
- The actual peak RSS of a full OfficeAgent build -- the prerequisite
  for choosing `-m`.

## Disk is the opposite story: nobody is close

```
BOX  DISK   DISK_FREE  DISK_PCT
c01  1007G  909G       5%
c02  1007G  909G       5%
c03  1007G  926G       4%
c04  1007G  948G       1%
```

1T per box, 5% used at the high-water mark (c01/c02 carry the
container image and a populated node_modules; c04 carries neither).
Disk is not a constraint on this fleet -- memory is. Which is the
argument against ever solving a memory problem by shipping something
large to disk.
