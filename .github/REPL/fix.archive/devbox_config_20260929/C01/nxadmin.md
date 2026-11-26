# C01 / `nxadmin`

Dumped 2026-09-29T16:07Z from `CPC-bazho-RP0DF` as `bazhou@microsoft.com`.

REDACTED before writing: PEM keys, relay IP, JWT/JWE, long base64,
password/secret/token assignments.  The unredacted body stays in the
service -- it cannot be deleted (HTTP 405).

```
status: Succeeded
task: __INTRINSIC_PowerShell__ | runAs: None | status: Succeeded
command:
try { Set-LocalUser -Name 'nx' -Password <<REDACTED>> '<<REDACTED>>' -AsPlainText -Force) -PasswordNeverExpires $true -EA Stop; Write-Output 'PWSET=ok' } catch { Write-Output ('PWERR=' + ($_.Exception.Message -replace '\s+',' ')) }; if (-not (Get-LocalGroupMember -Group 'Administrators' -Member 'nx' -EA SilentlyContinue)) { Add-LocalGroupMember -Group 'Administrators' -Member 'nx' -EA SilentlyContinue }; Write-Output ('INADMIN=' + [bool](Get-LocalGroupMember -Group 'Administrators' -Member 'nx' -EA SilentlyContinue)); $u=Get-LocalUser -Name 'nx'; Write-Output ('NX=' + $u.Name + ',enabled=' + $u.Enabled)
```

### Scanner findings

What a security scan sees in the RETAINED (unredacted) log.
Fingerprints identify *which* secret leaked without reproducing it.

| kind | what | size | sha256:16 |
|------|------|------|-----------|
| PASSWORD | `inline SecureString literal` | 46 chars | `f365292e413765dc` |
| PASSWORD | `LocalUser password` | 113 chars | `2e1f8ade58b3b356` |

`C01/nxadmin` is **DIRTY**. The body cannot be deleted (HTTP 405); see plan 23 item 7.1 for the route.
