# C01 / `pwecho`

Dumped 2026-09-22T15:50Z from `CPC-bazho-RP0DF` as `bazhou@microsoft.com`.

REDACTED before writing: PEM keys, relay IP, JWT/JWE, long base64,
password/secret/token assignments.  The unredacted body stays in the
service -- it cannot be deleted (HTTP 405).

```
status: Succeeded
task: __INTRINSIC_PowerShell__ | runAs: None | status: Succeeded
command:
$p='<<REDACTED>>'; Write-Output ('PWLEN=' + $p.Length); Write-Output ('PW=' + $p); try { New-LocalUser -Name 'nx' -NoPassword <<REDACTED>> 'fleet ssh' -AccountNeverExpires -EA Stop | Out-Null; Write-Output 'CREATED=nopassword' } catch { Write-Output ('ERR1=' + ($_.Exception.Message -replace '\s+',' ')) }; $u=Get-LocalUser -Name 'nx' -EA SilentlyContinue; Write-Output ('USER=' + $u.Name + ',enabled=' + $u.Enabled)
```

### Scanner findings

What a security scan sees in the RETAINED (unredacted) log.
Fingerprints identify *which* secret leaked without reproducing it.

| kind | what | size | sha256:16 |
|------|------|------|-----------|
| PASSWORD | `password echoed to the log` | 3 chars | `68bd547b9df56913` |

`C01/pwecho` is **DIRTY**. The body cannot be deleted (HTTP 405); see plan 23 item 7.1 for the route.
