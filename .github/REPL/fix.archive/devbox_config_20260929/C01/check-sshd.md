# C01 / `check-sshd`

Dumped 2026-09-29T16:07Z from `CPC-bazho-RP0DF` as `bazhou@microsoft.com`.

REDACTED before writing: PEM keys, relay IP, JWT/JWE, long base64,
password/secret/token assignments.  The unredacted body stays in the
service -- it cannot be deleted (HTTP 405).

```
status: Succeeded
task: __INTRINSIC_PowerShell__ | runAs: None | status: Succeeded
command:
Write-Output ('SVC=' + (Get-Service sshd).Status); Write-Output ('PORT22=' + (Test-NetConnection 127.0.0.1 -Port 22 -InformationLevel Quiet -WarningAction SilentlyContinue)); $t = & 'C:\Windows\System32\OpenSSH\sshd.exe' -T 2>&1 | Select-Object -First 3; Write-Output ('CFGTEST=' + ($t -join '|'))
```

**Scanner view: no key material, relay address or tunnel indicator found.**
