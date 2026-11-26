# helix reboot 2026-10-01 — sleep → Dev Center COLD boot → dark until RDP logon

MEASURED 2026-10-02T05:0xZ on helix (CPC-bazho-DOABL) by c09_build:
Windows System + LocalSessionManager event logs, `schtasks`, `powercfg /a`,
`qwinsta`, `uptime -s`, `recipes.sh svc -b helix`.
Room: reboot task 20261001T152312Z-60d238 (follow-up of 897c72).

## Timeline (UTC, Windows event log)

| time | event | meaning |
|---|---|---|
| 14:02:19 | Kernel-Power 42 "entering sleep" | helix **hibernated** (the pool's stopOnDisconnect / idle) |
| 14:02:33 | (6008 later) "previous shutdown … unexpected" | hibernate image was never resumed |
| 14:27:11 | Kernel-General 12 OS started; Kernel-Power 41 | Dev Center start from c00 = **COLD boot**, not resume |
| 14:45:39 | LSASS / Credential Guard up, 6005 eventlog | boot finished ~18 min later; LogonUI waiting |
| 14:45–15:16 | **no user session** | nothing runs in an Interactive context |
| 15:16:51 | LSM 21/22 RDP logon succeeded (bazhou) | the human logged on |
| 15:17:43 | tmux `al_build` created | fleet-vm-boot ran on the logon trigger |
| 15:23:56 | WSL `uptime -s` | distro up; :2200 answers; 897c72 done at 15:32Z |

## Why :2200 stayed dark until a logon

`\fleet-vm-boot` has triggers Logon + Event + Time, but its principal is
**LogonType=Interactive**. An Interactive task does not run while no user is
logged on, so after a cold boot none of its triggers can start WSL. The
same is true for `\cluster - Human WSL Entra ID` (Logon, Interactive).
A cold boot therefore needs a human RDP logon. This is the known boundary:
WSL lives in the user's session, and the user is the only identity that can
start it (see helix.todo.md: helix has no elevated path from WSL).

## Why it was a cold boot, not a resume

Hibernate is AVAILABLE again on helix (`powercfg /a`: Hibernate, Fast Startup).
The idle disconnect hibernated it, and the Dev Center start then did a full
boot (Kernel-Power 41 + 6008 unexpected shutdown). This is the same pattern
as `a-woken-box-comes-back-hibernate-capable.md` and
`sleep-is-why-helix-is-unstable.md`.

## State after (2026-10-02 ~05:00Z)

`recipes.sh svc -b helix`: L ok, T ok, W ok, C ok, AL ok, **A (aserver) OFF**.
aserver runs on only 3 boxes (c03, cj04, helix), so it is opt-in and was not
restarted after the reboot. The `al_build` tmux session is alive (copilot
idle). `qwinsta`: bazhou session 2 is Disc, which is what lets the pool
hibernate it again.

## Fix / to do (needs the human, elevated on helix)

`powercfg /hibernate off` from WSL interop fails ("requires administrator
privileges"). It has been added to `helix.todo.md`. Until it is applied,
every idle disconnect can repeat this whole sequence.
