# The distro mesh is LIVE — 20/20, both /24s (2026-09-16)

For weeks plan-05 recorded "the mesh has never once worked" (mesh-verify
0/6, 0/20). As of 2026-09-16 the full 5×5 distro (:2200) mesh is GREEN,
20/20, exit 0. This file is the durable proof + the recipe, so no future
session re-derives it or re-opens the closed items.

## What is true now (measured, mux-cleared)

- **Every distro is MIRRORED and holds its OWN 10.30/17 address inside
  the distro** (not a 172.31.x NAT gateway):
  - m01/c01 10.30.2.154/17   m02/c02 10.30.2.95/17
  - m03/c03 10.30.5.71/17    m04/c04 10.30.5.25/17   m05/c05 10.30.5.74/17
  - c01 was the last NAT holdout (172.31.205.48/20 → 10.30.2.154/17); its
    VM restart under the interactive owner applied the mirrored .wslconfig.
- **Every distro binds `0.0.0.0:2200` + `[::]:2200`.**
- **The full N*(N-1)=20 cell matrix passes**: a shell on A's distro runs a
  command on B's distro and gets B's hostname back, for every ordered pair,
  cross-/24 and intra-/24, both directions:
  ```
  FROM/TO  c01     c02     c03     c04     c05
  c01      --      PMBMN   8SBST   0U0P5   ZLP0K
  c02      RP0DF   --      8SBST   0U0P5   ZLP0K
  c03      RP0DF   PMBMN   --      0U0P5   ZLP0K
  c04      RP0DF   PMBMN   8SBST   --      ZLP0K
  c05      RP0DF   PMBMN   8SBST   0U0P5   --
  ```
  Hostnames: RP0DF=c01, PMBMN=c02, 8SBST=c03, 0U0P5=c04, ZLP0K=c05.

## No NSG change was ever needed

The historical "each box sees only itself, the /24s don't route" reading
(plan 2.9 BLOCKED banner) was a **closed PORT read as a closed NETWORK**:
the destination distros were mid-wipe with no :2200 listener. Once they
served, cross-/24 :2200 was True in both directions. A refused connection
cannot distinguish "network blocks this" from "nothing is listening" —
prove the destination serves before blaming a route.

## Mirrored projects via HNS, NOT a host socket (the 3.5 "projection fault")

Under WSL **mirrored** networking, the distro's listener is surfaced on the
host's 10.30 NIC through the HNS/vmswitch data path. It does **NOT** appear
as a Windows-host socket, so `netstat -ano | grep :2200 LISTENING` and
`Get-NetTCPConnection -LocalPort 2200` on the HOST are **EMPTY and that is
correct**, not a fault. The only valid probe is whether a PEER can reach
`10.30.x:2200` — if it can (it does), the host is projecting it.

## The mux-lie trap (still applies)

ssh reuses a live ControlMaster WITHOUT re-dialling, so a socket opened over
the relay makes a "direct" alias answer instantly and wrongly. Before
trusting ANY reachability reading:
```
rm -f ~/.ssh/cm-*
ssh -o ControlMaster=no -o ControlPath=none -o BatchMode=yes -o ConnectTimeout=10 <alias> ...
```

## mesh-verify.sh was dialling the wrong path (two fixes, commit 935ef0d)

The transport was always fine once mirrored engaged; the ACCEPTANCE TOOL
dialled a path that bypassed the keys, so it reported 0/20 over a working
mesh. Both fixed:

1. **Inner hop** dialled `root@IP` — a raw IP bypasses the distro's
   generated `~/.ssh/config` (which maps `mNNwsl` → `IdentityFile
   ~/.ssh/nx.rsa`), offers NO key, and fails `Permission denied
   (publickey)` though the key is correct. Now dials the `mNN` alias, with
   an explicit `-i ~/.ssh/nx.rsa` fallback.
2. **Outer hop** dialled `cNNwsl` — absent from the mesh-first driver
   config (which carries the `mNN` family from the 1.0d generator). And
   **ssh does NOT honour `$HOME` for config lookup** — only `-F` does — so a
   `HOME=tmp` override does not help; the name simply fails to resolve. Now
   prefers the `mNNwsl` alias the live config actually carries, falling back
   to `cNNwsl` for a relay-config driver.

## The mesh key is nx.rsa, not a separate ~/.ssh/mesh

The convention landed on `~/.ssh/nx.rsa` (mode 0600) as the single fleet
private key on every distro, shipped by `bin/fleet-mesh-keys.sh` (RULE-9)
over the relay. The generated `~/.ssh/config` names every peer `mNNwsl` →
`HostName <10.30>` `Port 2200` `User root` `IdentityFile ~/.ssh/nx.rsa`.
Do NOT regenerate keys to "fix" a dark cell — authorized_keys on every box
trusts this one key; regenerating invalidates the whole fleet at once.

## Manual per-peer proof recipe (no tool needed)

```bash
rm -f ~/.ssh/cm-*
ssh -o ControlMaster=no -o ControlPath=none -o BatchMode=yes m02wsl \
  'ssh -i ~/.ssh/nx.rsa -p 2200 -o ControlMaster=no -o ControlPath=none \
       -o BatchMode=yes -o StrictHostKeyChecking=no root@10.30.5.74 hostname'
# -> CPC-bazho-ZLP0K   (m02's distro reaching m05's distro cross-/24)
```

## Plan-05 items this closed

Goal G2 (mesh any-node-to-any-node), G5 (mirrored yields subnet access);
Phase 2 [17/17] DONE (2.3/2.4/2.4a/2.4b/2.4c/2.5/2.9/2.10/2.12/2.17 all
green); Phase 3 [5/5] DONE (3.5 projection fault). Commits 935ef0d,
610ba42.

## What still blocks (NOT the mesh)

- **G1 / plan 1.4** — local ADO credential mint on m03/m04/m05 hangs on a
  COLD DPAPI/MSAL token cache. Needs one interactive Windows-side logon per
  box (browser/DPAPI). Impossible headlessly (no RDP; S4U refused for Entra).
  m01/m02 pass (warm cache). This is a field action, not a code fix.
- **Phase 3b.4 / Phase 4** — folding the bootstrap channel into
  provision.ps1 and the from-scratch wipe+reprovision. Deliberately NOT run
  autonomously: the user ruled Phase 4 is careful, one-box, step-by-step
  work, and its test wipes a box (irreversible).
