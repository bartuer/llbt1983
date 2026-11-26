# Windows node.exe silently deleted by Intune "Node.js seek-delete" -- install it the managed way

Plan: (link "../159.Windows.node.exe.24.install.path.fix.org.txt" 0). History: 58 G.469, G.471-G.473, G.479.

## What happened
- WSL boxes reach Windows through `node.exe` for the broker token (tserver `bin/ado-token.mjs`,
  lserver `src/auth/acquire-token.ts`). Provision (`bin/win-node.ps1`, plan 58 G.469) unzipped a
  portable node into `C:\tools\node-v24.14.0-win-x64` and pinned it via `ADO_TOKEN_WINDOWS_NODE` /
  `L_WINDOWS_NODE` (fleet-token drop-in `10-windows-node.conf`, `/etc/environment`, `.bashrc`).
- Corporate Intune Proactive Remediation **"Node.js seek-delete v0.10.3"**
  (policy 96b27a5e-0872-43e7-91b9-581541bf7846, scripts in `C:\Windows\IMECache\HealthScripts`,
  ACL-locked; log `C:\ProgramData\Microsoft\IntuneManagementExtension\Logs\AgentExecutor.log`)
  scans incrementally for UNMANAGED node, kills its PIDs and deletes the binary
  (`deleted=N`). The scan is incremental, so boxes fall one at a time, hours apart.
- Nobody on our side deleted it. Reinstalling to C:\tools only re-arms the next delete (cj11: 34 min).

## Measured
- seek-delete classifies MSI/winget node under `C:\Program Files\nodejs` as **preserved**
  (c00/c02/c07 logs: deleted=0, preserved=2) and C:\tools node as deleted (cj04: deleted=6).
- `winget install --id OpenJS.NodeJS.LTS -e --silent --scope machine --accept-package-agreements
  --accept-source-agreements --disable-interactivity` works headless over WSL interop (rc=0, v26.13.0).
- Both consumers already fall back to `C:\Program Files\nodejs\node.exe` when the env path does not
  exist -> cj04 recovered token rc:3->0, llm 502->200 by winget + `systemctl restart fleet-token` alone.

## Rule
- Windows node lives ONLY at the vendor default `C:\Program Files\nodejs` (winget, MSI fallback),
  registered in Uninstall. No env override; consumers find it by default. Never C:\tools.
- Same class as WebView2: Windows-side runtimes go where Windows management expects them.

## Guard (never silent again)
- `bin/heartbeat.sh` cell `winnode`: `pf` ok; `absent` or `+override` bad.
- `bin/svc-reconcile.py` files a box-pinned repair task in room repair for a bad cell, remedy =
  `service-provision.sh BOX` step 5b (win-node.ps1 + override removal).

## Gotcha
- Running powershell.exe inside an ssh heredoc: it eats the rest of stdin. Use `</dev/null`.
