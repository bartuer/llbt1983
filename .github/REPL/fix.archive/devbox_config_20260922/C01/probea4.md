# C01 / `probea4`

Dumped 2026-09-22T15:50Z from `CPC-bazho-RP0DF` as `bazhou@microsoft.com`.

REDACTED before writing: PEM keys, relay IP, JWT/JWE, long base64,
password/secret/token assignments.  The unredacted body stays in the
service -- it cannot be deleted (HTTP 405).

```
status: Succeeded
task: __INTRINSIC_PowerShell__ | runAs: None | status: Succeeded
command:
$p = Join-Path $env:ProgramFiles 'WSL\wsl.exe'; Write-Output ('WSLEXE=' + (Test-Path $p)); Write-Output ('USERS=' + (((Get-ChildItem C:\Users -Directory -EA SilentlyContinue).Name) -join '|')); Write-Output ('WINSSHD=' + (Get-Service sshd -EA SilentlyContinue).Status)
```

**Scanner view: no key material, relay address or tunnel indicator found.**
