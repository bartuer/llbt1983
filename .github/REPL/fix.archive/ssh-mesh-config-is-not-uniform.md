# The ssh mesh config is not uniform anywhere — 13..51 on WSL, 0..3 elsewhere

MEASURED 2026-09-19, `grep -c '^Host '` per tier per box.

```
BOX  WSL_HOSTS  HUMAN_HOSTS  CTR_HOSTS
c01  51         0            2
c02  36         0            1
c03  13         0            2
c04  13         0            2
c05  47         0            3
```

Three findings, and only the third is the one that was reported:

1. **No two WSL boxes agree.** 13 / 36 / 47 / 51. A config that differs
   per box means `ssh mNNwsl` works from one box and fails from another,
   and the failure is `Could not resolve hostname` — which reads as a dead
   peer rather than an absent alias.
2. **The human tier has NOTHING, 5/5.** `/home/bazhou/.ssh/config` does
   not exist on any box. Every `-t u` hop that appears to work is using
   root's config or an explicit `-i`/`-p`.
3. **The container has 1-3 blocks** where the distro has dozens.

## What the shape should be

The generator already knows it. `fleet.py sshconfig` emits, per box, this
stem set — measured on c02's 36-block config:

```
5 x mNNwsl   5 x mNNwin              <- mesh route, 10.30.x direct
5 x cNNwsl   5 x cNNwin   5 x cNNu   <- relay route
5 x cNN                              <- bare = container :2222
+ helix / helixwsl / helixwin / sv / host / devcontainer / *
```

The user's "15 + 1" is that set seen per-route: **15 peer aliases plus
the one local pair** (`host` from inside the container, `devcontainer`
from the distro). It must grow when a box joins — which is exactly why it
is GENERATED from the inventory and must never be hand-maintained.

## Why the container has almost none

`bin/ctr-ssh-host-fix.sh` writes the container's `Host host` block and
nothing else — it exists to fix the RETURN LEG (container -> its own
distro), documented there:

> The container's `Host host` block names PORT 22 while the distro's sshd
> listens on 2200. Copying the key alone fixes 0 of 5 boxes.

That is correct and narrow. **Nothing ever gives the container the 30
mesh aliases**, so from inside a container no peer box is nameable.

`bin/fleet-mesh-keys.sh` distributes the config to distros; its own
comments mention the container port (`m01 container :2222`) as a
DESTINATION, not as a place that receives a config.

:trap: **A WORKING `ssh host` IS NOT A WORKING MESH.** The container can
reach its own distro, which makes the tier look provisioned. Every peer
is still unreachable by name, and that only shows up when something tries
to fan out FROM a container.

:trap: **COUNT THE BLOCKS, DO NOT TEST ONE ALIAS.** `ssh m03wsl` working
from c02 says nothing about c03, whose config has 13 blocks to c02's 36.
The per-box count is the measurement; a single successful hop is not.

:trap: **`grep -c '^Host '` COUNTS THE LINE, NOT THE ALIASES.** A block
may carry several names (`Host c01 c01ctr`), so the count is a lower
bound on aliases and an exact count of blocks. Compare like with like.
