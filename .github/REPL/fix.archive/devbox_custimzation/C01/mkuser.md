# C01 / `mkuser`

Dumped 2026-09-22T15:50Z from `CPC-bazho-RP0DF` as `bazhou@microsoft.com`.

REDACTED before writing: PEM keys, relay IP, JWT/JWE, long base64,
password/secret/token assignments.  The unredacted body stays in the
service -- it cannot be deleted (HTTP 405).

```
status: Succeeded
task: __INTRINSIC_PowerShell__ | runAs: None | status: Succeeded
command:
$sec=ConvertTo-SecureString '<<REDACTED>>' -AsPlainText -Force; if (-not (Get-LocalUser -Name 'nx' -EA SilentlyContinue)) { New-LocalUser -Name 'nx' -Password $sec -FullName 'fleet ssh' -Description 'fleet ssh account' -PasswordNeverExpires -AccountNeverExpires | Out-Null }; if (-not (Get-LocalGroupMember -Group 'Administrators' -Member 'nx' -EA SilentlyContinue)) { Add-LocalGroupMember -Group 'Administrators' -Member 'nx' }; $u=Get-LocalUser -Name 'nx'; Write-Output ('USER=' + $u.Name + ',enabled=' + $u.Enabled); Write-Output ('INADMIN=' + [bool](Get-LocalGroupMember -Group 'Administrators' -Member 'nx' -EA SilentlyContinue))
```

### Scanner findings

What a security scan sees in the RETAINED (unredacted) log.
Fingerprints identify *which* secret leaked without reproducing it.

| kind | what | size | sha256:16 |
|------|------|------|-----------|
| PASSWORD | `inline SecureString literal` | 46 chars | `f365292e413765dc` |
| PASSWORD | `LocalUser password` | 104 chars | `eb5ad4d03d26bcdd` |

`C01/mkuser` is **DIRTY**. The body cannot be deleted (HTTP 405); see plan 23 item 7.1 for the route.
