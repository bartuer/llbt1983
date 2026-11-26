# fleet firewall scope -- one `fleet-wsl` rule per tier (plan 32)

Trigger: [firewall.issue.md](firewall.issue.md) -- lserver :11434 and wserver
:47390 are shared island resources; c01 -> c00:11434 returned `000` while
:2200 answered.

## The 5-port audit (before, measured 2026-09-25/26)

| port  | service      | host-fw rule                    | hyperv rule          |
|-------|--------------|---------------------------------|----------------------|
| 2200  | distro sshd  | `fleet-mesh-2200` 10.30/16 ONLY | `fleet-wsl-2200` Any |
| 2222  | container    | `fleet-mesh-2222` 10.30/16 ONLY | `fleet-wsl-2222` Any |
| 11434 | lserver      | **none**                        | **none**             |
| 11435 | fleet-token  | **none**                        | **none**             |
| 47390 | mcp/wserver  | **none**                        | **none**             |

Two ports scoped to the wrong region set, three with no rule at all. Under
mirrored WSL both tiers must admit a port, and the hyperv default is Block, so
a 0.0.0.0 listener was dark to every peer. Windows drops out-of-scope traffic
silently, so this looks exactly like a dead service.

## After (2026-09-26)

- One rule named `fleet-wsl` on BOTH tiers: ports `2200,2222,11434,11435,47390`,
  RemoteAddress = `10.12/16,10.18/16,10.26/16,10.30/16` (+ the box's own /17
  when it is in an unseen block). Written by `bin/box-bootstrap.sh` 3c,
  `bin/harness-up.ps1`, `bin/provision.ps1` -- same object, so they cannot drift.
- `bin/fleet-fw-verify.sh`: 30/31 GREEN (helix not elevated), no legacy rules.
- Same-island reach: 11434/11435 OPEN from c02 (sea) and cj00 (japan) to
  every tested peer. Was closed everywhere.

## Why a port-named rule family drifts

A rule per port means N objects to audit and widen, and N chances to forget
one -- which is exactly how three ports ended up with zero. `-LocalPort` takes
a list, so name the rule after the TIER and give it every port.

## First-writer-wins is not idempotence

`if (-not (Get-NetFirewallRule ...)) { New-... }` looks idempotent, but it
freezes every rule at its birth value: a box created under the 10.30-only
scope keeps that scope forever, and re-running the provisioner is a no-op on
exactly the boxes that need repair. Always `Set-` an existing rule. Tested:
hand-narrow the rule, re-run box-bootstrap, and it converges back.

## Retiring old rules safely

The legacy hyperv rules were `Any`, the new one is the fleet /16s. A route that
enters from outside those ranges (a tunnel or relay) would lose its door. So
`bin/fleet-fw-retire-legacy.sh` snapshots the old rules into a restore .ps1,
deletes them, and restores them after 90s unless a FRESH ssh session touches
`/tmp/fleet-fw-keep`. Rollback tested unconfirmed on c02 (5/5 restored), then
30/30 boxes CONFIRMED + KEPT.

## Negative results -- what the firewall cannot fix

1. **:47390 is bound to 127.0.0.1** (`wwwrootsdx/service/src/service-main.ts`,
   `TCP_HOST`, deliberately with no host parameter, since the endpoint has
   no auth). The rule carries 47390, but island visibility needs a
   wwwrootsdx decision to revisit the no-auth ruling. Plan 32 CKP-3.5.
2. **Cross-project / NSG boundaries.** c02 cannot reach c09-c13 on ANY port
   (including :2200) while helix reaches their :11434 through the same rule.
   Earlier, identical firewalls on both sides with the host fw disabled
   still dropped cj00 <- c16. The deciding NSG/SDN rules live in subscriptions
   we cannot enumerate, so an unreachable box is not always fixable from the
   box. A new box may land in an unreachable segment, and the only way to
   find out is to measure (`fleet-connect.py`).

## Rollout traps met

- `ssh` in a `for ... &` loop without `-n` eats stdin, so every box looks dark.
- A stale default interop socket (`/run/WSL/1_interop`, c06/c07) makes every
  `.exe` fail with "Invalid argument"; pick a live `*_interop`.
- c00's remote is `msradki`, not `origin`; use `git pull`/upstream, not
  `origin/master`.
- Boxes behind `ProxyJump` (cj05/06/08 via cj00) drop out of a 31-way parallel
  sweep; one retry or a direct re-run turns them GREEN.
- Don't pull on a box with a dirty checkout (cj01: another session's WIP).
  Run the script from `/tmp` instead, knowing `$_here`-relative files are
  missing there.
