# C01 / `probea6`

Dumped 2026-09-29T16:07Z from `CPC-bazho-RP0DF` as `bazhou@microsoft.com`.

REDACTED before writing: PEM keys, relay IP, JWT/JWE, long base64,
password/secret/token assignments.  The unredacted body stays in the
service -- it cannot be deleted (HTTP 405).

```
status: Succeeded
task: __INTRINSIC_PowerShell__ | runAs: None | status: Succeeded
command:
$k='HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Lxss'; $n=(Get-ChildItem $k -EA SilentlyContinue | ForEach-Object { (Get-ItemProperty $_.PSPath).DistributionName }) -join '|'; Write-Output ('DISTRONAMES=' + $n); $u='HKU:\'; New-PSDrive -PSProvider Registry -Name HKU -Root HKEY_USERS -EA SilentlyContinue | Out-Null; Write-Output ('HIVES=' + (((Get-ChildItem HKU: -EA SilentlyContinue).Name | Where-Object {$_ -notmatch 'Classes'}).Count))
```

**Scanner view: no key material, relay address or tunnel indicator found.**
