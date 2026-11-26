# C01 / `sshdlog2`

Dumped 2026-09-22T15:50Z from `CPC-bazho-RP0DF` as `bazhou@microsoft.com`.

REDACTED before writing: PEM keys, relay IP, JWT/JWE, long base64,
password/secret/token assignments.  The unredacted body stays in the
service -- it cannot be deleted (HTTP 405).

```
status: Succeeded
task: __INTRINSIC_PowerShell__ | runAs: None | status: Succeeded
command:
$p=Join-Path $env:ProgramData 'ssh\administrators_authorized_keys'; $a=Get-Acl $p; Write-Output ('OWNER=' + $a.Owner); Write-Output ('ACL=' + (($a.Access | ForEach-Object { $_.IdentityReference }) -join '+')); $e=@(Get-WinEvent -LogName 'OpenSSH/Operational' -MaxEvents 20 -EA SilentlyContinue); Write-Output ('EVTN=' + $e.Count); foreach ($x in $e) { Write-Output ('EV:' + ($x.Message -replace '\s+',' ')) }
```

**Scanner view: no key material, relay address or tunnel indicator found.**
