# Why boxes keep going dark after a reboot, and how to stop it

Status: DESIGN, 2026-10-19, c00_repair_orch (repair orch). Evidence: [wu-26h2-dark-2026-10-18/](wu-26h2-dark-2026-10-18/README.md)
(9 boxes, 82 box-hours dark). Earlier write-ups this builds on:
[c08-survived-windows-update-reboot-2026-10-16.md](c08-survived-windows-update-reboot-2026-10-16.md),
[fleet-vm-boot-is-not-a-boot-task.md](fleet-vm-boot-is-not-a-boot-task.md),
[interactive-logon-task-needs-a-logged-on-user.md](interactive-logon-task-needs-a-logged-on-user.md),
[winrm-wakes-a-dark-box-without-a-human.md](winrm-wakes-a-dark-box-without-a-human.md),
[helix-reboot-2026-10-01-postmortem.md](helix-reboot-2026-10-01-postmortem.md).

## 1. Root cause (two halves; both must hold for a box to go dark)

**A. Something we do not control reboots the box.** Intune/Autopatch pushes the update and enforces a deadline:
feature 7 d, quality 2 d, grace 1 d, NoAutoReboot=0. USO (MoUsoCoreWorker, SYSTEM) restarts the box in a
quarter-hour maintenance slot, usually 01:30 China time. Local brakes do not hold:
- The pause (UX, until 10-21) was ignored, and SetDisablePauseUXAccess=1.
- NoAutoRebootWithLoggedOnUsers=1 does not count a Disconnected session.
- No active hours are set (only c10 has local 15-0).

Measured: 21 of 31 boxes restarted in 14 days. Cadence is at least one quality update a month plus feature
waves. **We cannot make reboots stop. We can only make them harmless.**

**B. After a reboot, nothing brings WSL back without a human.** The only boot path is `fleet-vm-boot`, a
LogonTrigger task for the Interactive principal. Logon-free alternatives are closed:
- S4U and "run whether logged on or not" are refused for an Entra-only account.
- R-NORELAY forbids new Windows scheduled tasks (fleet-wsl-*).
- No ARSO: BitLocker is off on every box, and there is no ARSO policy.

The user ruled to keep fleet-vm-boot. A rebooted box therefore sits at the Windows logon screen until a
human RDPs in. **Every box that survived a reboot (c08, c12, c13, c14, c15, cj02, cj03, cj11) survived
because a human signed in soon enough.** None had a mechanism.

Half B has a third factor that turns minutes into hours: **nobody was told**. The 9 went dark at 17:31Z, and
the first report came at 02:28Z from a peer that happened to look. svc-reconcile already raises `ssh:down`,
but only as a repair task to sessions. The *human*, the only actor who can fix it, is told only after that
task fails ("dark BOX: ... needs a human").

## 2. Design: five layers, cheapest and most certain first

Each layer is independent and has its own test. Layers 1-3 are code in this repo. Layer 4 mostly exists.
Layer 5 needs a human or admin.

### L1. Forecast: warn before the restart (svc-reconcile, read-only)
- **Signal** (per box, from its own WSL via powershell.exe; the same probe as rb3/rb4):
  - the `RebootRequired` key under WindowsUpdate\Auto Update or UpdateOrchestrator
  - or USO `Schedule Wake To Work` NextRunTime
  - plus the deadline = install-pending date + policy days.
- **Action:** once per box per update, post `issue --to human` in repair: "BOX will be restarted by
  Autopatch at ~T UTC; afterwards RDP-sign-in HOST". Also post `maint` for that window, so L2 does not spam a
  known outage. If the box is an island lead (cj00, c00, c16), say so and name the backup.
- **Why first:** zero risk, and it turns a 9 h surprise into a scheduled 5-min sign-in.
- **Test:** an offline unit test feeds the rb3/rb4 fixture rows (c04/cj00/cj07 = RebootRequired=True,
  NextRunTime 10-23 07:00 local) and expects 3 forecasts with the UTC time. A box with RebootRequired=False
  yields none. Live check: `svc-reconcile --dry-run` lists c04, cj00 and cj07 today.

### L2. Detect: a dark box pages the human in minutes, not hours
- **Signal:** `ssh:down` while :135 or ping answers (Windows up, distro dark), for a box that was READY at
  the previous tick.
- **Action:** post `issue --to human` **on the first tick**, deduplicated per box per boot. Do not wait for
  the repair task to fail. Name the hostname and say "RDP sign in from a real laptop, then Disconnect (not
  Sign out)".
- **Test:** an offline svc-reconcile test with a fixture grid where cj09 is `ssh:down` for the first time
  expects one `issue --to human` naming CPC-bazho-TH36B in that SAME tick's actions. A second tick adds
  nothing.

### L3. Self-heal: DCOM wake from a same-island peer (bin/wsl-wake.sh --dcom)
- **Recipe** (58 G.45, measured on c15/sydney 2026-10-10, without a logon). From the peer's Windows side:
  1. `New-CimSession` with `-Protocol Dcom` to the target.
  2. Read the owner SID (S-1-12-1-*) from `Win32_UserProfile`.
  3. `Win32_Process.Create` with `reg load HKU\SID C:\Users\bazhou\NTUSER.DAT`.
  4. `Win32_Process.Create` with the holder `wsl.exe -d Ubuntu -u root -- sh -c "systemctl start ssh;
     exec sleep infinity"`.
  5. Grade the **port** (:2200 from the peer), not vmwp.
- **Fits the rules:** it is not a scheduled task, not a relay and not a tunnel. It is a one-shot remote
  process start, like the existing WinRM path. wsl-wake.sh today exits 2 ("NO LOGON ... not waking") or 3
  (WinRM refused, e.g. ServerNotTrusted on cj), and those are the branches where `--dcom` goes.
- **Limits, stated honestly:**
  - It is proven logon-free only on c15/sydney. On cj09 (G.153) the hive was already loaded, so **the
    logon-free path on the main island is UNPROVEN** (DCOM itself works there).
  - The holder dies on WSL shutdown (G.46) and on the next reboot, so it is a bridge to L4, not a cure.
  - The services that need the user's desktop (Excel-backed servers) may stay down. ssh and the room come
    back, which is enough for the fleet to see and manage the box.
- **Wire-up:** svc-reconcile's `ssh:down` task already says "bin/wsl-wake.sh BOX from an island peer". With
  `--dcom` as the fallback after exit 2/3, the claimant can heal it. The L2 page still goes to the human,
  because the durable fix is the logon.
- **Test:**
  - Unit: `wsl-wake.sh --dcom --dry-run IP PEER` prints the CIM calls with the resolved SID.
  - Live (a planned reboot, under `maint`): reboot one idle odsp box, then run `wsl-wake.sh --dcom` from a
    peer. Expect `ssh BOXwsl true` rc=0 with **no 4624 type 2/10 for bazhou after boot**.
  - Repeat on one cj box, which settles the main-island question.

### L4. Durable: human sign-in, then re-bootstrap (exists; close one gap)
- After an RDP logon, `fleet-vm-boot` fires and starts the logon-session holder (survives Disconnect).
  Then run `sudo bash bin/box-bootstrap.sh`, which every WSL should always run. This is what recovered all
  9 (verdict=OK each).
- **Gap:** the bootstrap was run by hand from c00. Add an in-distro systemd unit that runs
  `box-bootstrap.sh` once per Windows boot id when the distro starts. The distro already starts on
  fleet-vm-boot or on L3, so this needs no new Windows task and R-NORELAY is untouched.
- **Test:** after the L3 live reboot (and again after a human logon), the bootstrap marker records the
  current boot id with no manual call, and the RESULT line is READY.

### L5. Policy asks (need a human or admin; post as HITL, do not self-serve)
1. **Restart window:** Intune active hours or a scheduled install time, so forced restarts land when a
   human is awake to sign in (e.g. 09:00-10:00 China time), not at 01:30. Combined with L1 this gives at
   most about 1 h dark.
2. **ARSO:** enable "Sign-in and lock last interactive user automatically after a restart" by policy.
   Default ARSO needs BitLocker, which is off on every box. Whether the policy works without BitLocker on
   an Entra Cloud PC is UNTESTED, and the test would be one box under `maint`. If it works, it removes
   half B entirely.
3. **Ring placement:** stagger each island's boxes across Autopatch rings, so one wave cannot take down a
   whole island including its lead.

### L6. Managed early restart: we pick the time, not Autopatch (plan 108 G)
L1 tells us days ahead which boxes Autopatch will restart. Rather than wait for the 01:00 wave, restart an
idle one ourselves while the human is on duty, one box per island at a time:
- `bin/wu-forecast.sh -b all --candidates` lists every pending box (RebootRequired=True) with
  `idle yes | no WHY`. Busy means a BUSY `cli -r` session, a claimed room task with needs.box=BOX, a bench
  process (`eval-run.sh | server.py bench | askbench | gold-bench`), or an island lead hub with an open or
  claimed task wave. The idle check lives in `bin/wu_idle.py`.
- `bin/wu-restart.sh --dry-run BOX` prints the resolved host, island, role, bak and the six steps, plus
  every refusal reason. It changes nothing.
- `bin/wu-restart.sh --ack HITL_ID BOX` runs it live. It refuses (rc 3) when the box is not idle, when
  another box on the same island has a `wu-restart` maint window, when the box has no pending update, or
  when the box is a lead or orch box and its bak does not answer ssh. Otherwise it posts
  `maint box=BOX until=+90m wu-restart` and `issue --to human` (RDP HOST in ~10 min), then triggers
  `shutdown.exe /r /t 60 /c "fleet wu-restart"` through the WSL->Windows powershell.exe (same WSL_INTEROP
  trap as wu-pause.sh). It waits for ssh down, Windows :135/ping and ssh up, trying `wsl-wake.sh --dcom`
  once after 10 min of Windows-up. Then it runs box-bootstrap.sh (RESULT READY) and re-reads wu-forecast
  for the build and rr values. For a lead box it starts room-dispatch on the bak while the box is down and
  stops it after. It posts a `finding` with old->new build and dark seconds.
- Order for the 10-19 wave: c04 (odsp worker) first, then cj07 (main sentinel-b), then cj00 (main lead)
  LAST, with the c10 handover.
- MEASURED 2026-10-19 07:5xZ (dry-run only): c04 resolved to CPC-bazho-O35AU, odsp, worker, bak c03, GO.
  cj00 was refused with "main hub with 12 open/claimed task(s)". The live `-b all --candidates` gave c04
  `no bench running (4 procs)`, but the same probe a minute later found 0, so treat a busy result as
  point-in-time and re-check before going live.
- PENDING (needs the human on duty, hitl 20261019T075334Z-54cfe5 on repair, re task 20261019T071344Z-d03e44): the live restarts (G.3 c04,
  G.4 cj07 then cj00). They will measure the trigger (does `shutdown /r` alone install the staged update?),
  the dark minutes per box, and what the human had to do. Fill those in here once they run.

## 3. What NOT to do (already measured or ruled out)
- Do not add a boot-triggered or S4U Windows task: S4U is refused for an Entra-only account, and new
  Windows tasks are banned by R-NORELAY.
- Do not drop fleet-vm-boot: user ruling.
- Do not use the local "pause updates" to hold the box: MDM overrode it (pause until 10-21 was ignored on 10-18).
- Do not sign out after the RDP repair; **Disconnect**. Sign-out ends the session that holds WSL.

## 4. Order of work
| # | layer | where | owner | risk |
|---|---|---|---|---|
| 1 | L2 page-human-now | bin/svc-reconcile.py | repair task | none |
| 2 | L1 forecast | bin/svc-reconcile.py + rb3/rb4 probe | repair task | none (read-only) |
| 3 | L3 --dcom | bin/wsl-wake.sh | repair task, then a live test under maint | low |
| 4 | L4 auto re-bootstrap | distro unit + box-bootstrap.sh | repair task | low |
| 5 | L5 policy | Intune | HITL --to human | n/a |
| 6 | L6 managed early restart | bin/wu-restart.sh + wu-forecast --candidates | orch, human on duty | low (one box/island) |

Immediate: c04, cj00 (main lead) and cj07 have RebootRequired=True and are still on 26200. The expected
restart is around 10-22 23:00Z (10-23 07:00 local). This is posted to repair as a forecast now, which is
L1 done by hand.
