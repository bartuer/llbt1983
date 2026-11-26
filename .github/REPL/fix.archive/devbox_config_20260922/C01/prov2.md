# C01 / `prov2`

Dumped 2026-09-22T15:50Z from `CPC-bazho-RP0DF` as `bazhou@microsoft.com`.

REDACTED before writing: PEM keys, relay IP, JWT/JWE, long base64,
password/secret/token assignments.  The unredacted body stays in the
service -- it cannot be deleted (HTTP 405).

```
status: Failed
task: __INTRINSIC_PowerShell__ | runAs: None | status: Failed
command:
Set-Service sshd -StartupType Automatic; Start-Service sshd -EA SilentlyContinue; $s=Get-Service sshd -EA SilentlyContinue; Write-Output ('SVC=' + $s.Status + ',' + $s.StartType); $f=Join-Path $env:ProgramData 'ssh\administrators_authorized_keys'; $k='ssh-rsa <<REDACTED long base64 blob>> bazhou@nixbase2'; $e=''; if (Test-Path $f) { $e = Get-Content $f -Raw }; if ($e -notlike "*$k*") { Add-Content -Path $f -Value $k }; icacls $f /inheritance:r /grant 'Administrators:F' /grant 'SYSTEM:F' | Out-Null; Write-Output ('KEY=' + (Test-Path $f) + ',lines=' + @(Get-Content $f).Count)
```

**Scanner view: no key material, relay address or tunnel indicator found.**
