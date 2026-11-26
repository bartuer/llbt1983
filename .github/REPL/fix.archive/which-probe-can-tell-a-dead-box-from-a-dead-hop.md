# Which probe can tell a dead BOX from a dead HOP

Measured 2026-09-18 while trying to run plan 14 item 3.5 arm (a), the
reboot arm. It needs one box it is allowed to reboot. Finding out
whether such a box existed took four probes, and **three of them lied**.

## The chain, and why the top-level error names nothing

```
cNN (container) -> ProxyJump cNNwsl -> ProxyCommand ssh -W <ip>:2200 cNNwin
```

A break at any hop surfaces identically at the top:

```
Connection to UNKNOWN port 65535 timed out
```

`UNKNOWN` and `65535` are placeholders — not the host, not the port
being dialled. The message cannot distinguish "the box is off" from
"the distro's sshd is down" from "the recorded IP is wrong".

## The one probe that discriminates

Run the `ProxyCommand`'s own forward by hand. The far-side sshd either
greets you or it does not:

```bash
ip=$(awk '/^Host c05wsl/{f=1} f&&/ProxyCommand/{print $5; exit}' \
        ~/.ssh/config | cut -d: -f1)
ssh -q -o BatchMode=yes -o ConnectTimeout=10 -o ControlPath=none \
    -W "$ip:2200" C05win </dev/null
```

```
c01  -W 10.30.2.154:2200  ->  SSH-2.0-OpenSSH_10.2p1 Ubuntu-2ubuntu3.6
c05  -W 10.30.5.74:2200   ->  (silence)
```

**A banner is proof of life at the far end of the entire chain.** Nothing
else in this investigation produced a fact that clean, and it is cheap.

## The three that lied — each with its control

Every one of these was run against **c01, which demonstrably works**.
That control is what exposed them; without it each would have become a
confident wrong finding.

| probe | said | why it is useless |
|---|---|---|
| `ssh cNNwin 'echo up'` | `up` on **4/4** | grades the WINDOWS layer only. c04/c05 answer here and are still unreachable at the WSL tier. |
| `wsl.exe -l -v` over ssh | *"no installed distributions"* on **5/5** | an sshd session cannot see the console user's distro registration. **Said this about c01 too.** |
| `Get-NetTCPConnection -LocalPort 2200` | count **0** on c01 AND c05 | the distro listens inside its own network namespace; Windows never sees the socket. |

The second one nearly shipped as a root cause. I had already written
"c02/c03 have no WSL distro installed — this is a provisioning gap" when
I ran it against c01 and got the same message back.

> **Run the negative probe against the box you KNOW works.** If it fails
> there too, the probe is broken, not the box. This is the cheapest
> check available and it has now caught the same class of error twice.

## What was actually wrong with c04/c05

Not dead boxes. `ssh c04win`/`c05win` both answer, and c05 reports **2
`vmmemWSL` processes**, so the distro VM is running. The `-W` forward to
`10.30.5.74:2200` is what fails.

### CORRECTION 2 (the right one) 2026-09-18 — THE BOX WAS NEVER DOWN

Correction 1 below replaced "address drift" with "the distro's sshd is
down". **That was also wrong**, and the repo's own hard rule is what
finally settled it:

> **WHEN A WSL-TIER PROBE FAILS, TEST PORT 22 AS THE CONTROL.** It
> shares the host, the subnet and the NSG, but none of the WSL stack.
> — `.github/copilot-instructions.md:656`

Applied **cross-box** (from c01's Windows to c05), which is the
direction the NSG governs:

```
c01win -> 10.30.5.74 : 22    ->  False   (the documented NSG block)
c01win -> 10.30.5.74 : 2200  ->  TRUE    (c05's distro sshd, ALIVE)
```

So c05's sshd was listening the whole time. Proof — a shell on it,
reached by jumping through **c01win** instead of c05win:

```bash
ssh -o "ProxyCommand=ssh -q -W 10.30.5.74:2200 C01win" \
    -i ~/.ssh/nx.rsa root@10.30.5.74 'hostname; uptime -p'
# CPC-bazho-ZLP0K
# up 1 day, 22 hours, 46 minutes
```

**The fault is the ProxyCommand topology, not the box.** `~/.ssh/config`
routes every box through *its own* Windows host
(`ssh -W <ip>:2200 cNNwin`). Under **mirrored networking** the distro
holds the *same address as Windows* — measured inside c05: `inet
10.30.5.74`, default gateway `10.30.0.1` (the LAN router, not a WSL NAT
host), sshd `LISTEN 0.0.0.0:2200`. So `cNNwin -> <its own ip>:2200` is a
**self-connection**, and that is the case that fails. Routed through a
*different* box's Windows host it works first time.

That also explains the uptime: 1 day 22 hours. Nothing had crashed.

:trap: this makes `(unreachable)` on a default sweep mean "the hop this
config chose is broken", never "the box is down" — and the two demand
opposite responses. Rebooting c05 to "fix" it would have destroyed a
healthy 2-day-old distro and proved nothing.

### It is FLEET-WIDE: 4/4, not one sick box

Generalised the alternate hop to every box that had been reading
`(unreachable)`:

```
c02  10.30.2.95  -> SSH-2.0-OpenSSH_10.2p1 Ubuntu...
c03  10.30.5.71  -> SSH-2.0-OpenSSH_10.2p1 Ubuntu...
c04  10.30.5.25  -> SSH-2.0-OpenSSH_10.2p1 Ubuntu...
c05  10.30.5.74  -> SSH-2.0-OpenSSH_10.2p1 Ubuntu...
```

**Every one alive**, uptimes 1 day 22 h to 2 days 3 h. The fleet was
never down; the config was wrong on 4/4 and had been for days.

This is the uniformity trap from the head of this file, inverted: a
column that is uniformly RED is evidence about the probe just as much as
a column that is uniformly green. Four boxes agreeing they are
unreachable read as "the fleet is down" and meant "the one hop they all
share is broken".

**And the false red was HIDING real grading.** Over a working hop, c04
answers the gate's own facts — `rg=y jq=y p11434=up`. Those cells were
never being measured; the row died before reaching them.

:trap: one probe in that same sweep reported `token=DOWN` on c04. It was
a **probe artifact** — a wrong health path in my ad-hoc one-liner, not
the gate's. Checked before filing it: `p47390=LISTEN` and
`fleet-token.service active/enabled` on **4/4**. A hand-rolled probe
written to diagnose another probe's lie is not automatically honest.

### CORRECTION 1 2026-09-18 — it is NOT an address drift

An earlier revision of this note concluded that the recorded mesh IP and
the box's real address had **drifted apart**. **That was wrong**, and it
is worth keeping as a fourth entry in the lying-probes table above,
because it was an inference from an absence rather than a measurement.

Asked directly, c05's Windows host holds **exactly the recorded
address**:

```powershell
Get-NetIPAddress -AddressFamily IPv4 |
  Where-Object { $_.IPAddress -like '10.30.*' } |
  Select-Object -ExpandProperty IPAddress
# c05 -> 10.30.5.74      <- identical to fleet-ips.json
```

So `fleet-ips.json` is right, `fleet.py sshconfig` is right, and
re-deriving the address would have changed nothing. The forward fails
for a different reason: **the distro's sshd is not reachable on 2200**,
tested from the box's own Windows side with a working control —

```
c05win -> Test-NetConnection 10.30.5.74:2200  ->  False
c01win -> Test-NetConnection 10.30.2.154:2200 ->  True
```

The VM is running (c05 reports 2 `vmmem*` processes; c01 reports 1 —
itself worth a look, since one distro should not need two), so this is
a **service** fault inside a live distro, not a networking or config
fault. Repairing it means getting sshd back up in there, which needs a
channel that does not depend on sshd — the `schtasks /XML` +
owner-SID path, not another `ssh`.

:trap: the wrong diagnosis was *actionable*, which is what made it
dangerous. "Re-derive the IP into `fleet-ips.json` and regenerate" is a
concrete, plausible repair that would have edited a correct file, proved
nothing, and left the real fault untouched.

## The consequence for plan 14

Item 3.5 arm (a) has **no legal box**:

| box | wsl tier | verdict |
|---|---|---|
| c01 | up | FORBIDDEN — plan 13 has 10 open items; 3.5's own `:NOTE:` binds |
| c02, c03 | unreachable | — |
| c04, c05 | unreachable | dead hop, not dead box |

The item stays open on its own terms. What was measured instead, on
c01: the three units that must survive a reboot are `active` **and**
`enabled` (`wwwrootsdx-mcp.timer`, `lserver-supervise.timer`,
`fleet-token.service`). That is the strongest claim available without a
reboot — configuration proves *intent* to return; only the reboot proves
it *does*. Recording the weaker fact as the stronger one would be the
exact false green plan 14 exists to delete.
