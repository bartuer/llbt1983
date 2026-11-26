# C01 / `who1`

Dumped 2026-09-29T16:07Z from `CPC-bazho-RP0DF` as `bazhou@microsoft.com`.

REDACTED before writing: PEM keys, relay IP, JWT/JWE, long base64,
password/secret/token assignments.  The unredacted body stays in the
service -- it cannot be deleted (HTTP 405).

```
status: Succeeded
task: __INTRINSIC_PowerShell__ | runAs: None | status: Succeeded
command:
Write-Output ('ME=' + [Security.Principal.WindowsIdentity]::GetCurrent().Name); $f=Join-Path $env:ProgramData 'ssh\administrators_authorized_keys'; Write-Output ('KEYHEAD=' + (Get-Content $f -TotalCount 1).Substring(0,30)); $u=@(Get-LocalUser | Where-Object {$_.Enabled} | Select-Object -Expand Name); Write-Output ('USERS=' + ($u -join '|'))
```

**Scanner view: no key material, relay address or tunnel indicator found.**
