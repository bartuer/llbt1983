# The MDE plug-in for WSL restarts WSL on every install or update

MEASURED 2026-10-01 from cj00. Research on c01 is in `/workspace/defender/ARCHITECTURE.md`.

## Symptom
WSL's uptime resets fleet-wide in waves (cj island 09-23 06:xx and 09-29 11:xx;
c island 09-29 and 09-30 03:5x) while **Windows does not reboot** (c01 LastBootUpTime
09-29 19:10Z, distro reboot 09-30 03:53Z).

## Root cause
`DefenderforEndpointPlug-in.dll` is loaded by `wslservice.exe`. Windows Update installs a new
version (`MDE.WSL_x64_<ver>.msi`, KB "Microsoft Defender for Endpoint plug-in for WSL").
Restart Manager has to free the locked DLL, so it **stops the WSL Service**, which ends the VM
and every distro, then restarts the service. c01's Windows event logs:

```
03:51:30 WU 43        install started: MDE plug-in for WSL
03:52:13 RM 10000     Restart Manager session start
03:52:19 RM 10006     'WSL Service' could not be shut down   (retried)
03:52:24 plug-in log  VM_STOPPED, "All VMs are stopped"; 03:52:26 SESSION_CLOSE
03:52:37 MSI 1033     2.26.921.1 installed; wslservice restarted; SESSION_START
03:52:39 RM 10003     Restarting 'WSL Service'
03:53:11 distro boot  (fleet-vm-boot / keepalive re-started the VM)
```

## Fleet evidence
The plug-in log `C:\ProgramData\Microsoft\Microsoft Defender for Endpoint plug-in for WSL\diag\wsl-plug-in-logs.txt`
logs `Defender Plugin: <ver>` at each SESSION_START. On every reachable box, every version
change is preceded by VM_STOPPED and SESSION_CLOSE in the same minute. Lineage seen:
1.25.825.2 -> 1.26.813.1 -> 2.26.921.1 (some boxes skipped 1.26). Every box that answered
(29/31) was on 2.26.921.1 on 2026-10-01.

## What to do
- Nothing on the WSL side can prevent it; it is a Windows Installer service restart.
- The defence is recovery: plan 31's `fleet-vm-boot` task plus wsl-keepalive bring the VM back
  in about 30s. A box without the task stays dark until a human logs on.
- Long-running WSL jobs must survive a VM restart (tmux sessions do not).
- Probe for it: `grep -a 'Defender Plugin:\|VM_STOPPED\|SESSION_' <log>`.
