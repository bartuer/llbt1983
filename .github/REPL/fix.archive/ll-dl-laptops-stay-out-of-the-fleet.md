# ll and dl stay OUT of the fleet: decision NOT to add the laptops

DECIDED 2026-11-04 by user ruling ("record the decision not add"), on c07.

## The boxes

| alias | Windows host | reach | power |
|---|---|---|---|
| ll | DESKTOP-MTU7IN0 | `ssh c00wsl 'ssh ll ...'` (sea tunnel) | laptop, battery |
| dl | DESKTOP-7BM977C | `ssh c00wsl 'ssh dl ...'` (sea tunnel) | laptop, 2 batteries |

Both were set to never sleep on 2026-11-04. The settings are in the Balanced plan, are 0 on AC and DC, and every value was
read back: STANDBYIDLE, HIBERNATEIDLE, HYBRIDSLEEP, VIDEOIDLE, LIDACTION, UNATTENDSLEEP. They were set via
`/mnt/c/Windows/System32/powercfg.exe` from WSL. The critical-battery action was left at
shutdown on purpose.

## Decision

**Do NOT add ll/dl to `bin/fleet-ips.json`, to `-b all`, or to `-b each`.**
`all` stays the 31 WSL hosts. Do not create a `laptops` group either. The
user declined that option as well.

## Why not (drawbacks weighed against benefits)

- **Repair-task noise**: svc-reconcile turns every `?` box into a repair task. A
  closed or traveling laptop would page the fleet forever.
- **Reachability**: the only path is c00wsl plus the sea tunnel. When c00 or the tunnel is down, both
  boxes vanish together, and a sweep has to wait on the slowest hop.
- **Battery and heat**: `populate`, `yarn install` and svc builds are fleet-scale writes. A drained
  battery still shuts the box down because the critical action is shutdown.
- **Windows-side state** (power, Windows Update reboots) is invisible to Linux probes.
- **Clock and time zone**: the laptop clocks read 17:55 while the fleet read 09:55, an 8-hour offset.
- **Count invariant**: docs, benches and the N/31 denominators all assume 31.

The benefits we gave up: a single `fleet-ssh.sh` sweep reaching them, drift visibility, and an extra
off-island worker. The decision judged these not worth the noise.

## How to reach them instead (manual, on demand)

```bash
for b in ll dl; do ssh c00wsl "ssh -o ConnectTimeout=10 $b 'uptime'"; done
```

Measured 2026-11-04: ll had WSL up 14:53 and Windows up 1d 20:18. dl had WSL up 1d 2:09 and Windows up 1d 03:37.

:*** `/fleet_ssh all` NOT LISTING ll/dl IS CORRECT, NOT A BUG. *** Do not
"fix" it by adding them to the inventory. Revisit only on a new user ruling.
