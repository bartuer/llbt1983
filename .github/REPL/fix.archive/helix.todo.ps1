# helix.todo.ps1 -- run ON helix in an ELEVATED PowerShell (plan 02 item 1.4). See helix.todo.md.
& C:\Windows\Temp\pin-wv2-149.ps1 -SkipExcelKill; & C:\Windows\Temp\pin-wv2-149.ps1 -CheckOnly; "pin CheckOnly rc=$LASTEXITCODE (want 0)"; wsl -e bash -lc 'pgrep -f "6010:127.0.0.1:6010" >/dev/null || ssh -fN -L 6010:127.0.0.1:6010 c03; curl -s -m5 localhost:6010/health | head -c 60; echo'
