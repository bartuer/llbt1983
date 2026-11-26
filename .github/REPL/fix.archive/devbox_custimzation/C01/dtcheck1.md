# C01 / `dtcheck1`

Dumped 2026-09-22T15:50Z from `CPC-bazho-RP0DF` as `bazhou@microsoft.com`.

REDACTED before writing: PEM keys, relay IP, JWT/JWE, long base64,
password/secret/token assignments.  The unredacted body stays in the
service -- it cannot be deleted (HTTP 405).

```
status: Succeeded
task: __INTRINSIC_PowerShell__ | runAs: None | status: Succeeded
command:
$d=(Get-Command devtunnel -EA SilentlyContinue).Source; $w=(Get-Command winget -EA SilentlyContinue).Source; Write-Output ('DT=' + $(if($d){'present'}else{'absent'}) + ';WG=' + $(if($w){'present'}else{'absent'}))
```

**Scanner view: no key material, relay address or tunnel indicator found.**
