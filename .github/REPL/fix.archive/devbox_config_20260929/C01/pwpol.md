# C01 / `pwpol`

Dumped 2026-09-29T16:07Z from `CPC-bazho-RP0DF` as `bazhou@microsoft.com`.

REDACTED before writing: PEM keys, relay IP, JWT/JWE, long base64,
password/secret/token assignments.  The unredacted body stays in the
service -- it cannot be deleted (HTTP 405).

```
status: Succeeded
task: __INTRINSIC_PowerShell__ | runAs: None | status: Succeeded
command:
$o = net accounts 2>&1 | Out-String; Write-Output ('POL=' + ($o -replace '\s+',' ')); secedit /export /cfg $env:TEMP\sec.inf /areas SECURITYPOLICY | Out-Null; $c = Get-Content $env:TEMP\sec.inf | Where-Object { $_ -match 'Password|Complex|Length' }; Write-Output ('SEC=' + (($c -replace '\s+','') -join '+'))
```

**Scanner view: no key material, relay address or tunnel indicator found.**
