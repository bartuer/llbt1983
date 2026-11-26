# C01 / `dtchk2`

Dumped 2026-09-29T16:07Z from `CPC-bazho-RP0DF` as `bazhou@microsoft.com`.

REDACTED before writing: PEM keys, relay IP, JWT/JWE, long base64,
password/secret/token assignments.  The unredacted body stays in the
service -- it cannot be deleted (HTTP 405).

```
status: Succeeded
task: __INTRINSIC_PowerShell__ | runAs: None | status: Succeeded
command:
$d=(Get-Command devtunnel -EA SilentlyContinue); $w=(Get-Command winget -EA SilentlyContinue); $vs=Test-Path 'C:\Program Files\Microsoft Visual Studio'; Write-Output ('DT=' + [bool]$d + ';WG=' + [bool]$w + ';VS=' + $vs)
```

**Scanner view: no key material, relay address or tunnel indicator found.**
