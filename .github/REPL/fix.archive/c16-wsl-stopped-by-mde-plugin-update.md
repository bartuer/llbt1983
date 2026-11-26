# c16 "Ubuntu crash" 2026-09-25 = WSL service restarted by the MDE-for-WSL update

The distro did not crash. Windows Update installed **Microsoft Defender for
Endpoint plug-in for WSL 1.26.813.1**. The MSI's Restart Manager stopped
`WSL Service`, and that powered the utility VM off **cleanly**. Nothing
restarted the distro afterwards, so it stayed dark for 3h25m until the human
logged back in.

## Timeline (UTC; from c16's own logs, read after it came back)

| time | source | event |
|---|---|---|
| 09:30:33 | Win32_OperatingSystem | Windows last boot. Windows stays up for the whole incident. |
| 10:20:26 | journal boot -1 | distro up |
| 11:37:14 | TS-LocalSessionManager 40 | RDP session 2 disconnected (reason 28) |
| 13:58:32 | WindowsUpdateClient 43/19 | security platform update, then MSRT |
| 14:00:16 | WindowsUpdateClient 43 | *Installation Started: MDE plug-in for WSL* |
| 14:00:40 | RestartManager 10000 | Restart Manager session starts |
| 14:00:40 | journal | `sshd Received signal 15`, sessions removed, orderly systemd shutdown |
| 14:00:43 | journal | `systemd-poweroff.service`, "Shutting down" |
| 14:00:43-44 | Hyper-V-VmSwitch 234/69 | WSL VM NICs disconnected and ports deleted (VM id 6D56B91D) |
| 14:00:45 | RestartManager 10002 | *Shutting down application or service 'WSL Service'* |
| 14:00:59 | RestartManager 10003 | *Restarting 'WSL Service'* (the service only, **not the distro**) |
| 14:00:59 | WindowsUpdateClient 19 | *Installation Successful* |
| 17:24:59 | TS 25 | the human reconnects over RDP |
| 17:25:22 | journal boot 0 | distro up again (new VM id E87CD20B) |

## Why the keepalive guards did not help

- `vmIdleTimeout=-1` and the `wsl-keepalive` unit (`sleep infinity`,
  `Restart=always`) both keep a *running* VM from idling out. Stopping the
  WSL service kills every VM, and neither guard is consulted.
- The journal shows a clean poweroff: no OOM, no panic, no crash dump
  (`WSL_ENABLE_CRASH_DUMP=1` is set, and `wsl-crashes` is empty). From
  inside the distro it looks exactly like `wsl --shutdown`.
- c16 has **no `fleet-vm-boot` task** (see `wsl-activation.tsv`), so no
  Windows-tier action brought the distro back. The WSL service came back
  at 14:00:59, but a service with no client starts no VM. This is plan-31
  cause 4 ("nothing re-ran") triggered by a service restart instead of a
  host reboot.

## c16 is not the only box; the rest of the fleet shows the same pattern

The same sweep on 2026-09-25 counted System event 19 for "plug-in for WSL"
and RestartManager 10002 for "WSL" over the last 14 days (`up` = distro
start time):

| box | MDE-WSL installed | RM stopped WSL | distro up since |
|---|---|---|---|
| c17 | 09-22T10:05 | 09-22T10:05 | 09-23 03:52 |
| cj00 | 09-23T06:26 | 09-23T06:26 | 09-23 06:47 |
| cj06 | 09-23T06:25 | 09-23T06:25 | 09-23 07:15 |
| cj07 | 09-23T06:25 | 09-23T06:25 | 09-23 06:48 |
| cj10 | 09-23T06:24 | 09-23T06:24 | 09-23 06:50 |
| c01-c08, helix | - | - | older |

In every row the install and the Restart Manager stop fall in the same
minute, and the distro comes back later. The same update is rolling
through the fleet, and it takes the distro down on each box it reaches.

## Fix direction (plan 31)

- The restart path must also fire on **WSL-service start**, not only on
  host boot. A `fleet-vm-boot` task triggered only at logon or boot would
  have missed this. Candidate triggers: an event trigger on RestartManager
  10003 "Restarting 'WSL Service'", or on Service Control Manager 7036 for
  WslService entering Running.
- The task name must stay `fleet-vm-*` (R-NORELAY; `fleet-wsl-*` = 0).

## Side fix 2026-09-25: c16 `fleet-token.service:1: Assignment outside of section`

Line 1 of `/etc/systemd/system/fleet-token.service` on c16 was
`Warning: Permanently added '[10.12.0.249]:2200' (ED25519) to the list of known hosts.`
The unit was copied with ssh **stderr merged into the file** (`2>&1` or a
pty-backed `ssh ... cat`), so the host-key warning became the first line.
systemd ignored it and the service still ran, but every daemon-reload logged
the error.  Fix: delete line 1 (md5 now equals c05's, `c25cad10...`),
daemon-reload, restart; 0 errors.  Fleet scan of 16 boxes: no other file
carries the line.  :trap: when copying a file over ssh, use
`-o LogLevel=ERROR` and never merge stderr into the destination.

Same visit: c16 bazhou had no `credential.helper`, so `git fetch` in
`/workspace/lserver/L-server` prompted for a username.  Set it to
`/opt/fleet-token/bin/git-credential-fleet` (as on c06); fetch OK,
HEAD = origin/master = e8d7e30.
