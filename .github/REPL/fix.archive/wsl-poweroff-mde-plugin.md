# WSL poweroff 2026-09-29: MDE plug-in for WSL (Windows Update)

The fleet's WSL VMs were powered off by Windows Update.  Windows itself did not reboot.

- Cause: WU installed "Microsoft Defender for Endpoint plug-in for WSL"
  (MDE.WSL_x64_2.26.921.1.msi).  During the MSI, RestartManager stops
  wslservice.exe.  The distro then logs `systemd-logind: The system will power
  off now!`, and 10 s later WSL logs `InitTerminateInstanceInternal ...
  reboot(RB_POWER_OFF)`.  Nothing inside Linux asked for it (no sudo/poweroff).
- Scope (measured 14:45Z): 18 boxes installed it on 09-29 between 06:09Z and
  14:37Z, and WSL `uptime -s` is 30 s after each install.  Not yet
  installed: c01-c04 c10 c16 cj03 cj04 cj07 helix.  Unreachable: c06 c09 c14 c15.
- Recovery: `fleet-vm-boot` (bin/fleet-vm-boot.ps1) fires on RestartManager
  10003 FullPath=wslservice.exe with a 30 s delay.  It worked on 17/18.
- c07 was down for 8 h (06:48 -> 14:38): RM sessions ran 06:47:52 -> 06:48:41, but no
  10003 for wslservice.exe was logged, so the task never fired.  The task's
  last run was 09-25 with result 1.
- Gap: the event trigger is the only restart path after boot.  Candidate fix
  (not applied): add a repeating time trigger to fleet-vm-boot.  It is
  MultipleInstancesPolicy=IgnoreNew, so it is a no-op while WSL is held.

Diagnose: `journalctl -b -1 | tail` (poweroff line), then the Windows System log
provider WindowsUpdateClient Id 19, and the Application log RestartManager 10000/10001/10003.

## Tally, 14:55Z
- 20 boxes installed it (the 18 above plus c14 07:32:33 and c15 07:29:58).  19 came back
  by themselves about 30 s later.  c07 FAILED (8 h down).
- c06 (10.30.5.73): ping ok and :135 open, but :2200 closed from c00, helix and cj00.
  Windows is up and WSL is down, the same shape as c07 (not yet confirmed).
- c09 (10.30.5.155): no ping and no :135.  The whole VM is off or hibernated, which is a different cause.
- relay `sea` healthy: tunnels 22201 c00, 22202 cj00, 22203 c16 and 23023 helix all work end-to-end.
