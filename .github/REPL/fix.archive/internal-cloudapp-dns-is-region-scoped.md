# `*.internal.cloudapp.net` resolves INSIDE a region and nowhere else

MEASURED 2026-09-25, prompted by a user reading `lsof -i tcp:2200` on cj11
and seeing `cpc-bazho-uskmo.internal.cloudapp.net:2200`.

## Is that hostname cj11?  YES

Three independent repo records agree, and none of them is the others'
source:

    26.south.east.asia.org.txt:1465   .0.250 USKMO
    25.japan.east.from.helix.org.txt:1152   cj11 USKMO
    a-clean-box-with-no-boot-task-cannot-be-restarted.md:75   HOST=CPC-bazho-USKMO

`CPC-bazho-USKMO` is cj11, `10.12.0.250`.  The suffix is Azure's internal
DNS zone for the VNet, so `lsof` is showing the box's own FQDN as the
local end of the listener -- i.e. **sshd on cj11 is bound and listening**,
which is itself the useful signal.

## Does the hostname give a CROSS-REGION route?  NO

| observer | `cpc-bazho-uskmo.internal.cloudapp.net` |
|---|---|
| helix (eastasia, 10.18) | **NO-RESOLVE** |
| cj00 (japaneast, 10.12) | `10.12.0.250` |

Same for `cpc-bazho-p6kxe` (cj00): resolves to `10.12.0.153` inside the
region, does not resolve from helix.

`internal.cloudapp.net` is **VNet-scoped Azure-provided DNS**.  A peer in
the same VNet resolves it; an observer in another region has no DNS server
that knows the zone.  So the FQDN is not a cross-region address and
**cannot substitute for the IP** in `fleet-ips.json`.

:trap: IT RESOLVES TO THE ADDRESS WE ALREADY HAVE.  Even inside the region
the answer is `10.12.0.250` -- the same private IP the fleet files carry.
The hostname buys **readability**, never reachability.  A dial by FQDN and
a dial by IP took the identical path and both returned OPEN from cj00.

## Where the hostname IS worth using

It is stable across a box's lifetime while the private IP is a DHCP lease.
So for an INTRA-region peer (mesh configs, `service-provision.sh` pushes,
the `matrix` recipe) the FQDN is the more durable key.  For anything that
must work from another region -- helix drives all of them -- it is unusable
and the measured IP remains the only answer.

## And cj11 was never dead

The same session had cj11 dark on `:22`, `:2200` and `:2222` from helix and
recorded as unmeasurable.  After the user logged on:

    cj00  -> cj11:2200   OPEN  (by FQDN and by IP)
    helix -> cj11:2200   OPEN
    ssh    -> HOST=CPC-bazho-USKMO  UP=up 3 minutes  Ubuntu 26.04.1 LTS

`up 3 minutes` is the whole story: the interactive logon started the WSL
VM.  This is exactly the mechanism
[`a-clean-box-with-no-boot-task-cannot-be-restarted.md`](a-clean-box-with-no-boot-task-cannot-be-restarted.md)
names -- the box has **no `fleet-vm-boot` task**, so nothing starts the VM
unattended, and every other door needs a session that does not exist until
a human creates one.

:***_THAT_IS_THE_MISSING_BOOT_TASK,_NOT_A_NETWORK_FAULT. ***  A box that
only comes up when a human signs in is one `Register-ScheduledTask` away
from being self-starting, and `provision.ps1:828` already registers exactly
that task (`fleet-wsl-boot`, renamed `fleet-vm-boot`).  The scan-surface
sweep reports `FLEET-TASKS=none` on **19 of 19** measured boxes -- so this
is fleet-wide, not a cj11 property, and every one of them is a human logon
away from reachable.

cj11's scan surface, now that it is measurable: `none / gone / gone /
absent / 0` -- clean on all five columns, 19 of 29 boxes measured.
