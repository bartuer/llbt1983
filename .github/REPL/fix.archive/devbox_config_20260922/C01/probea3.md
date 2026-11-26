# C01 / `probea3`

Dumped 2026-09-22T15:50Z from `CPC-bazho-RP0DF` as `bazhou@microsoft.com`.

REDACTED before writing: PEM keys, relay IP, JWT/JWE, long base64,
password/secret/token assignments.  The unredacted body stays in the
service -- it cannot be deleted (HTTP 405).

```
status: Succeeded
task: __INTRINSIC_PowerShell__ | runAs: None | status: Succeeded
command:
$d=(Test-Path 'C:\Program Files\WSL\wsl.exe'); Write-Output "WSLEXE=$d"; $k=(Get-ChildItem 'C:\Users' -Directory -EA SilentlyContinue | Select-Object -Expand Name) -join ','; Write-Output "USERS=$k"; $s=(Get-Service sshd -EA SilentlyContinue).Status; Write-Output "WINSSHD=$s"
```

**Scanner view: no key material, relay address or tunnel indicator found.**
