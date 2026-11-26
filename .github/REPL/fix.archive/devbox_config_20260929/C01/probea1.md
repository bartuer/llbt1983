# C01 / `probea1`

Dumped 2026-09-29T16:07Z from `CPC-bazho-RP0DF` as `bazhou@microsoft.com`.

REDACTED before writing: PEM keys, relay IP, JWT/JWE, long base64,
password/secret/token assignments.  The unredacted body stays in the
service -- it cannot be deleted (HTTP 405).

```
status: Succeeded
task: __INTRINSIC_PowerShell__ | runAs: None | status: Succeeded
command:
$a=(Get-WindowsOptionalFeature -Online -FeatureName Microsoft-Windows-Subsystem-Linux).State; $b=(Get-WindowsOptionalFeature -Online -FeatureName VirtualMachinePlatform).State; Write-Output "BEFORE_WSL=$a"; Write-Output "BEFORE_VMP=$b"
```

**Scanner view: no key material, relay address or tunnel indicator found.**
