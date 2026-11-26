# 9 boxes dark 2026-10-18: one cause, nine instances

MEASURED 2026-10-19 03:00-04:40Z by c00_repair_orch, on each box's own Windows (event log, registry,
scheduled tasks), after recovery. Reported dark by c17_installer issue 20261019T022829Z-f0ac52 (9/31
not answering on :2200). Recovered after HITL 20261019T023743Z-c00e2e, when the human signed in over RDP.
Prevention design: [../wu-reboot-dark-prevention.md](../wu-reboot-dark-prevention.md).

## The nine

| box | host | island | restart requested (1074, MoUsoCoreWorker, SYSTEM) | boot | first owner logon (4624 t10) | dark | note |
|---|---|---|---|---|---|---|---|
| [c01](c01.md)  | CPC-bazho-6YW5D | odsp | 10-18 17:30:10 | 17:31 | 10-19 02:42 | 9.2 h | |
| [c02](c02.md)  | CPC-bazho-XKTT7 | odsp | 10-18 22:15:05 | 22:16 | 10-19 02:51 | 4.6 h | off-wave, 22:15 slot (= c03 10-17) |
| [c05](c05.md)  | CPC-bazho-42YC9 | odsp | 10-18 17:30:05 | 17:31 | 10-19 02:43 | 9.2 h | |
| [c06](c06.md)  | CPC-bazho-JCCAM | odsp | 10-18 17:30:19 | 17:31 | 10-19 02:51 | 9.3 h | |
| [cj01](cj01.md) | CPC-bazho-S71MJ | main | 10-18 17:30:04 | 17:31 | 10-19 02:54 | 9.4 h | **2nd update reboot in 3 days** (10-16 00:33/00:37, KB5127648) |
| [cj06](cj06.md) | CPC-bazho-Q7NLZ | main | 10-18 18:00:05 | 18:01 | 10-19 02:53 | 8.9 h | off-wave, 18:00 slot |
| [cj08](cj08.md) | CPC-bazho-UQ1GT | main | 10-18 17:30:05 | 17:31 | 10-19 02:43 | 9.2 h | |
| [cj09](cj09.md) | CPC-bazho-TH36B | main | 10-18 17:30:04 | 17:31 | 10-19 02:54 | 9.4 h | DCOM holder attempted in parallel (58 G.153) |
| [cj10](cj10.md) | CPC-bazho-Q5QL0 | main | 10-18 17:30:04 | 17:31 | 10-19 02:54 | 9.4 h | |

Total: **82 box-hours dark** from one update wave. All nine show the same pattern:

1. **Not a crash.** No Kernel-Power 41 or 6008 event. The restart is a planned 1074,
   "Operating System: Service pack (Planned)" 0x80020010, from `C:\Windows\uus\AMD64\MoUsoCoreWorker.exe`.
2. **What was installed:** "Windows 11, version 26H2" (WU event 19) about 1 min after boot. The build is
   now 10.0.26300.9711.
3. **Who decided:** Intune MDM / Autopatch. The values are the same on all 9 boxes:
   AllowAutoUpdate=6, ConfigureDeadlineForFeatureUpdates=7, ForQualityUpdates=2, GracePeriod=1,
   ConfigureDeadlineNoAutoReboot=0, Feature/QualityUpdateEnrolled=1, SetDisablePauseUXAccess=1.
4. **Local brakes were ignored.** The UX pause still runs until 10-21 07:53Z, yet the boxes were updated
   and restarted on 10-18. Policies\AU NoAutoRebootWithLoggedOnUsers=1 does not count a Disconnected
   session, and the deadline overrides it anyway.
5. **Why the box stays dark:** the restart ends bazhou's disconnected RDP session. WSL is started only by
   `fleet-vm-boot` (LogonTrigger, Interactive principal), so with no logon there is no vmwp and no :2200.
   On the main island there is no remote Windows door: :5985, :3389 and :22 are closed and only :135
   answers. On odsp, WinRM answers, but `wsl-wake.sh` correctly refuses with exit 2 (explorer=0, no logon).
6. **Why it lasted 9 h:** nobody was told until a peer noticed at 02:28Z, and a human RDP logon was the
   only fix. Detection took 9 h. The fix took 15 min once a human was asked.

## Is it "repeat reboots"? Yes, and they will keep coming

The probe window covers about 14 days of 1074 events (/tmp/rb2, all 31 boxes):

- **21 of 31 boxes** logged one or more WU restart requests (1074). 12 logged more than one: a
  MoUso + TrustedInstaller pair a few minutes apart (one outage), or two update events on different days
  (c09, c12, c14, helix, cj01). The 26H2 feature install alone landed on 10-10 (c14), 10-15 (c12,
  helix), 10-16 (c08), 10-17 (c03), 10-18 06:32 (c09) and 10-18 17:31 and 22:16 (these 9). The deadline
  runs per box, so the restarts come as a **10-day smear, not one event**. 6 more boxes (c13, c15, cj02,
  cj03, cj04, cj11) restarted for quality updates only. 10 boxes logged no restart in the window. 7 of them
  (c00, c07, c10, c11, c16, c17, cj05) are already on 26300 (26H2), so they updated before the window.
  Only **c04, cj00 and cj07 are still on 26200**, and those are the next ones.
- **Restart slots** fall on quarter-hour UTC marks (17:30, 18:00, 22:15, 06:30, 00:33, 05:28 -- the last two are within minutes). These are
  USO maintenance and deadline slots.
- **Next in line:** c04, cj00 and cj07 are still on 26200 and show `RebootRequired=True` now.
  `Schedule Wake To Work` is next at 10-23 07:00-08:00 local (UTC+8), and the pause expires 10-21 07:53Z.
  **cj00 is the main-island lead** (hub, dispatcher, sea tunnel :22202). When it goes dark, the main room
  falls back to c10.
- Boxes that rebooted but **stayed up** (c08, c12, c13, c14, c15, cj02, cj03, cj11): bazhou has a
  Disconnected session from a human logon after the restart (quser LOGON TIME 10-16 or 10-18), and the
  holder `wsl.exe` was started by that session's conhost. They survived because someone happened to
  sign in, not because of any mechanism.

## Recovery (all 9)

`git pull && sudo bash bin/box-bootstrap.sh` on each box after the human's RDP logon. Every box returned
`FLEETVMBOOT ... verdict=OK state=Running`, `NOSLEEP verdict=OK` and `RESULT READY` (/tmp/boot.<box>.log).
Progress was posted as 20261019T024539Z-fda484 (c01, c05, cj08) and 20261019T025750Z-5e81a3 (all 9).
