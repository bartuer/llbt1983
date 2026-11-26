# C01 / `who2`

Dumped 2026-09-29T16:07Z from `CPC-bazho-RP0DF` as `bazhou@microsoft.com`.

REDACTED before writing: PEM keys, relay IP, JWT/JWE, long base64,
password/secret/token assignments.  The unredacted body stays in the
service -- it cannot be deleted (HTTP 405).

```
status: Succeeded
task: __INTRINSIC_PowerShell__ | runAs: None | status: Succeeded
command:
$u=@(Get-LocalUser -EA SilentlyContinue | Where-Object {$_.Enabled -eq $true}); Write-Output ('LOCAL=' + (($u | Select-Object -Expand Name) -join '|')); $g=@(Get-LocalGroupMember -Group 'Administrators' -EA SilentlyContinue | Select-Object -Expand Name); Write-Output ('ADMINS=' + ($g -join '|'))
```

**Scanner view: no key material, relay address or tunnel indicator found.**
