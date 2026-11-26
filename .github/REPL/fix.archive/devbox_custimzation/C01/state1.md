# C01 / `state1`

Dumped 2026-09-22T15:50Z from `CPC-bazho-RP0DF` as `bazhou@microsoft.com`.

REDACTED before writing: PEM keys, relay IP, JWT/JWE, long base64,
password/secret/token assignments.  The unredacted body stays in the
service -- it cannot be deleted (HTTP 405).

```
status: Succeeded
task: __INTRINSIC_PowerShell__ | runAs: None | status: Succeeded
command:
$a=Test-Path C:\wsl\u.appx; $x=Test-Path C:\wsl\x; $t=@(Get-ChildItem C:\wsl -Recurse -Filter *.tar.gz -EA SilentlyContinue); $k='HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Lxss'; $n=@(Get-ChildItem $k -EA SilentlyContinue); Write-Output ('APPX='+$a+';XDIR='+$x+';TARS='+$t.Count+';DISTROS='+$n.Count)
```

**Scanner view: no key material, relay address or tunnel indicator found.**
