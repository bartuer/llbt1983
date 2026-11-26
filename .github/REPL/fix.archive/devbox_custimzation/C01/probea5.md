# C01 / `probea5`

Dumped 2026-09-22T15:50Z from `CPC-bazho-RP0DF` as `bazhou@microsoft.com`.

REDACTED before writing: PEM keys, relay IP, JWT/JWE, long base64,
password/secret/token assignments.  The unredacted body stays in the
service -- it cannot be deleted (HTTP 405).

```
status: Succeeded
task: __INTRINSIC_PowerShell__ | runAs: None | status: Succeeded
command:
$r = & "$env:ProgramFiles\WSL\wsl.exe" -l -q 2>&1 | Out-String; Write-Output ('DISTROS=' + ($r -replace '\s+','~')); Write-Output ('LXSS=' + (((Get-ChildItem 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Lxss' -EA SilentlyContinue).Name) -join '|'))
```

**Scanner view: no key material, relay address or tunnel indicator found.**
