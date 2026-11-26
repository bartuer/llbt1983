# C01 / `repair-sshd-adm`

Dumped 2026-09-29T16:07Z from `CPC-bazho-RP0DF` as `bazhou@microsoft.com`.

REDACTED before writing: PEM keys, relay IP, JWT/JWE, long base64,
password/secret/token assignments.  The unredacted body stays in the
service -- it cannot be deleted (HTTP 405).

```
status: Succeeded
task: __INTRINSIC_PowerShell__ | runAs: None | status: Succeeded
command:
$f='C:\ProgramData\ssh\sshd_config'; $c=Get-Content $f | Where-Object { $_ -notmatch 'AllowTcpForwarding yes' -and $_ -notmatch 'cluster 9' }; Set-Content -Path $f -Value $c -Encoding ASCII; Restart-Service sshd -Force; Write-Output ('SSHD=' + (Get-Service sshd).Status)
```

**Scanner view: no key material, relay address or tunnel indicator found.**
