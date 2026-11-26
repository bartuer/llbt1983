# C01 / `importprobe1`

Dumped 2026-09-22T15:50Z from `CPC-bazho-RP0DF` as `bazhou@microsoft.com`.

REDACTED before writing: PEM keys, relay IP, JWT/JWE, long base64,
password/secret/token assignments.  The unredacted body stays in the
service -- it cannot be deleted (HTTP 405).

```
status: Succeeded
task: __INTRINSIC_PowerShell__ | runAs: None | status: Succeeded
command:
$p = Join-Path $env:ProgramFiles 'WSL\wsl.exe'; $o = & $p --import probe C:\wslprobe C:\nonexistent.tar 2>&1 | Out-String; Write-Output ('IMP=' + ($o -replace '\s+','~'))
```

**Scanner view: no key material, relay address or tunnel indicator found.**
