# C01 / `min2`

Dumped 2026-09-22T15:50Z from `CPC-bazho-RP0DF` as `bazhou@microsoft.com`.

REDACTED before writing: PEM keys, relay IP, JWT/JWE, long base64,
password/secret/token assignments.  The unredacted body stays in the
service -- it cannot be deleted (HTTP 405).

```
status: Succeeded
task: __INTRINSIC_PowerShell__ | runAs: None | status: Succeeded
command:
Set-Service sshd -StartupType Automatic; Start-Service sshd; $s=Get-Service sshd; Write-Output ('SVC=' + $s.Status + ',' + $s.StartType)
```

**Scanner view: no key material, relay address or tunnel indicator found.**
