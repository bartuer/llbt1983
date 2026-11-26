# C02 / `c02cap`

Dumped 2026-09-22T15:50Z from `CPC-bazho-RP0DF` as `bazhou@microsoft.com`.

REDACTED before writing: PEM keys, relay IP, JWT/JWE, long base64,
password/secret/token assignments.  The unredacted body stays in the
service -- it cannot be deleted (HTTP 405).

```
status: Succeeded
task: __INTRINSIC_PowerShell__ | runAs: None | status: Succeeded
command:
Add-WindowsCapability -Online -Name 'OpenSSH.Server~~~~0.0.1.0' -EA SilentlyContinue | Out-Null; $c=(Get-WindowsCapability -Online -Name 'OpenSSH.Server*').State; Write-Output ('CAP=' + $c); Set-Service sshd -StartupType Automatic -EA SilentlyContinue; Start-Service sshd -EA SilentlyContinue; $s=Get-Service sshd -EA SilentlyContinue; Write-Output ('SVC=' + $s.Status + ',' + $s.StartType)
```

**Scanner view: no key material, relay address or tunnel indicator found.**
