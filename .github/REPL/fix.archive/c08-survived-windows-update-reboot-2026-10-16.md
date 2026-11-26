# c08 survived the 10-15 fleet reboot because its Windows Update stalled, not because it is configured better

MEASURED 2026-10-16 ~06:00-08:10Z, by c05_67_idle. Every box's Windows was
probed from its own WSL: the probe script went to
`/mnt/c/Users/Public/fleetprobe.ps1` and ran with
`/mnt/c/Windows/System32/WindowsPowerShell/v1.0/powershell.exe -File`.
A bare `powershell.exe` is not on PATH over ssh.
The probes covered the event log (1074/41), the registry (WU/MDM/CBS),
scheduled tasks, powercfg, quser and `wsl --version`.

## What happened

On 10-15 00:36 .. 10-16 05:59 UTC, **30/31 boxes' Windows rebooted**. On every
one of them, the last Event 1074 is a TrustedInstaller.exe "Operating System:
Upgrade (Planned)" restart (on cj04 it is MoUsoCoreWorker). That restart was
the 10-15 cumulative update (KB51276xx) plus the "Windows 11, version 26H2"
upgrade. **c08 did not reboot.** Its Windows has been up since 09-11 01:50
(its WSL restarted alone on 09-29, without a Windows reboot).

| | c08 | other 30 |
|---|---|---|
| Windows LastBoot | **09-11 01:50** | 10-15 .. 10-16 |
| Event 1074 in 20d | **0** | 2 (c07, c14: 4) |
| Event 41 in 20d | 0 | 0 |
| build | **26200.9448** | 26200.9711 / 26300.9711 / 26300.9457 |
| WU log, last 6d | Defender/Store/PowerShell only | KB51276xx + "26H2" install start |
| USO tasks (Schedule Wake To Work / Scan Static / Oobe Expedite) last run | **09-11 / 09-15 / 09-15** | 10-15 |
| reboot pending | **yes** (KB5121794 staged 10-14; CBS RebootPending, PendingFileRename) | — |
| WSL | 2.7.14.0 | 3.0.3.0 (arrived with the reboot) |
| bazhou session | Disc, logon 9/15 | Disc, logon 10/15 |

## The settings are identical, so they are NOT the reason

Checked on all 31 boxes. The values are the same everywhere:

- Pause until 2026-10-21T07:53Z (helix 10-19).
- `NoAutoRebootWithLoggedOnUsers=1`.
- MDM `PolicyManager\current\device\Update`: DeadlineQ=2, Grace=1, AllowAutoUpdate=6.
- Enrolled with "MS DM Server" as fooUser@microsoft.com. Each box has its own
  unique enrollment GUID, so c08's GUID is not special.
- High performance power plan; standby and hibernate on AC = 0 (never). **Sleep
  is not involved here.**
- One disconnected RDP session (bazhou).

## Root cause

c08's Update Orchestrator (USO) stopped scheduling around 09-11 .. 09-15. Its
wake, scan and expedite tasks have not run since then. As a result, c08 was
never offered the 10-15 update and 26H2 upgrade, so there was no planned
TrustedInstaller restart to run. **The cause is a stalled update agent, not a
setting.** c08 is now about a month of patches behind, and an update is
already staged and waiting for a restart.

## What other boxes can (and can't) learn from c08

1. **Don't copy c08.** Its long uptime comes from a broken update scheduler,
   and there is no setting you can copy. It will reboot as well: when the pause
   ends on 10-21, or when the deadline plus grace (2d+1d) expires. That restart
   could land in the middle of a bench run, which is worse than a planned one.
2. **The real lesson is that a Windows reboot is driven by MDM and is
   predictable.** The fleet-wide 10-15 reboot came from Intune's update
   deadline, not from sleep or a crash. Local Pause/NoAutoReboot did not stop
   it. Most likely the MDM deadline (2d+1d grace) overrides them; that part is
   inferred, not measured.
3. **To get c08-like uptime on purpose, own the restart instead of avoiding
   it:**
   - Before a long bench, check every box for `RebootRequired` /
     `CBS\RebootPending` (the probe above). Restart those boxes yourself first,
     then run the bench. A box restarted just before the run cannot be
     restarted by the deadline during it.
   - Track the pause expiry (10-21) and the MDM deadline as a fleet date, the
     same way we track pins.
   - After a restart, the 30 rebooted boxes came back to `svc` 31/31 HEALTHY
     and `harness` 31/31 HEALTHY. I did not check how much
     of that recovery was automatic.
4. **Use c08 as an early-warning signal.** A box whose Windows boot is older
   than the fleet's last reboot wave has a stalled update agent. Add a
   WINBOOT column (Event 1074 + LastBootUpTime) to the fleet sweep and treat
   "LastBoot older than the last wave" as a problem cell.

## Related findings in the same session (bench readiness, 2026-10-16)

- `core`: 3/31 -> **31/31** CORE=ok. `/usr/local/share/core/PIN` was still the
  10-08 bundle (5f575508) while `/usr/local/bin/bin2md` was already the 10-12
  pin (35ed6996), so `--check` said `miss=b2m-sha`. I ran
  `sudo bin/core-install.sh` (idempotent) on 28 boxes.
- `service` stage: 21/31 `(unreachable)` -> **31/31**. `-t u` has no `cNNu`
  Host block, so the sweep fell back to bare `ip:2200`. That fails for c09-c16,
  cj* and helix, which only route through their `cNNwsl` ProxyCommand. Fix in
  `fleet-ssh.sh`: when `{}$TIER` doesn't resolve, try `{}wsl` before the bare
  ip.

## Next

- Restart c08 in a quiet window and verify build 9711/26H2 + WSL 3.0.x. If
  USO is still stalled afterwards, run `UsoClient StartScan` /
  `wuauclt /detectnow` and check that WaaSMedicSvc is running.
