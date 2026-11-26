# First contact with a relay-free box: five bugs behind one symptom

**MEASURED 2026-09-22 on C00**, the first box provisioned with no relay,
no `nx` account and no Windows sshd. Every failure below presented as the
*same* line:

```
RESULT           NOT-READY
 why             nothing is listening on 2200
```

Five distinct causes wearing one symptom. That is the reusable lesson:
**a port with no listener is a class of failures, not a failure.**

## The chain, in the order it was hit

| # | cause | why it was invisible |
|---|---|---|
| 1 | no first-contact path at all | both bootstraps read the fleet key from the *Windows* store, which a relay-free box never has; the `if [ -f ]` is skipped and the script exits **0** with zero keys |
| 2 | distro came up on **NAT** | `.wslconfig` lives on Windows and `provision.ps1:689` used to write it — that file is not in the relay-free path |
| 3 | `apt` failure swallowed | `apt-get install ... >/dev/null 2>&1` threw away the one message explaining an empty port |
| 4 | systemd not PID 1 | every `systemctl` is a silent no-op that looks exactly like sshd refusing to start |
| 5 | `ssh.socket` **masked** | `systemctl restart ssh` → `Unit ssh.socket is masked` — and the mask was self-inflicted |

## The two that cost the most time

### `disable` does not clear a mask

Ubuntu ships sshd **socket-activated**: `ssh.socket` owns the port and
`sshd-socket-generator` renders its `ListenStream` from `sshd_config` at
*boot*. So editing the port and restarting leaves `sshd -T` reporting 2200
while systemd still holds an fd on 22 — config and reality disagree with
no error anywhere. Taking the service off the socket is correct.

The trap is the order, and then the stickiness:

```
systemctl disable --now ssh.socket
-> "Unit /etc/systemd/system/ssh.socket is masked, ignoring."
-> systemctl is-enabled ssh.socket  ->  STILL masked
```

**A box masked by an earlier run stays stuck forever**, and every restart
keeps failing. The working sequence is:

```bash
systemctl unmask ssh.socket
systemctl disable --now ssh.socket    # THIS severs ssh.service's TriggeredBy=
systemctl stop ssh.socket
systemctl mask ssh.socket             # only stops something re-enabling it
systemctl daemon-reload
```

The discriminator, on a healthy box:

```bash
systemctl show ssh -p TriggeredBy    # EMPTY = off the socket (correct)
```

### A listener is not reachability

MEASURED: sshd bound 2200 *inside* C00 and a peer's probe still timed out,
with c01 OPEN as the control in the same second.

```
C00  10.30.1.102:2200  closed/filtered
c01  10.30.2.154:2200  OPEN            <- CONTROL
```

Under **mirrored** networking the distro shares the *host* NIC, so the
**Windows firewall** governs traffic to the distro's port — a fact with no
visible symptom from inside the VM. `provision.ps1:214` created these
rules; that file is not in the relay-free path, so nothing did.

```powershell
New-NetFirewallRule -DisplayName 'fleet-mesh-2200' -Direction Inbound -Action Allow `
    -Protocol TCP -LocalPort 2200 -RemoteAddress 10.30.0.0/16 -Profile Any
New-NetFirewallRule -DisplayName 'fleet-mesh-2222' -Direction Inbound -Action Allow `
    -Protocol TCP -LocalPort 2222 -RemoteAddress 10.30.0.0/16 -Profile Any
```

:trap: scope to `10.30.0.0/16`, never `Any` — the mesh is intra-subnet.

:trap: `New-NetFirewallRule` needs an **elevated** Windows context. WSL
interop inherits whatever the distro was launched with, and `sudo` inside
Linux does **not** elevate the Windows side. If `box-bootstrap.sh` reports
`FIREWALL NONE`, run the two lines above in an Administrator PowerShell.

## The process failure, which cost more than any single bug

Two commits shipped a **message describing a fix whose diff was not in
it** (`ca740c8`, and again before `9474ace`). The box therefore kept
running the old code, the symptom did not move, and the next round of
debugging was aimed at the wrong layer. The user caught it both times:

> "the sshd start mask bug has not been fixed"

**Verify the artifact, not the intent:**

```bash
git diff --cached --stat                     # BEFORE committing
git cat-file -p <remote>/master:<path> | grep -c '<marker>'   # AFTER pushing
```

A commit message is a claim. The staged diff and the remote blob are
evidence. This repo already had the rule (`R-MEASURE`); it was not applied
to its own commits.

## Also recorded

- **The address moved** between runs: `10.30.3.63` → `10.30.1.102`. Under
  mirrored networking the distro carries the *host* address, and if that
  is DHCP it will move again across a reboot. Anything pinned to it —
  `fleet-ips.json`, ssh aliases, inventory rows — goes stale silently.
- **`fleet.py` cannot learn a relay-free box's IP.** `fleet.py:910` only
  probes boxes that already have a `cNNwin` alias, so a box with no relay
  port never gets an address and is *unaddressable*, not merely
  unreachable. That is why c06 is dark. The first address must be read
  from the box and written by hand.

## References

- `bin/box-bootstrap.sh` — the relay-free stage 1 all of this produced
- `bin/init.sh` — two lines: credential helper, then the clone
- `.github/REPL/21.provision.new.box.org.txt` item 1.0 — the plan gap
- `.github/REPL/fix.archive/stage1-bootstrap-deadlock.md` — the relay-era
  version of the same first-contact problem
