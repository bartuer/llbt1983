# C01 / `state2`

Dumped 2026-09-29T16:07Z from `CPC-bazho-RP0DF` as `bazhou@microsoft.com`.

REDACTED before writing: PEM keys, relay IP, JWT/JWE, long base64,
password/secret/token assignments.  The unredacted body stays in the
service -- it cannot be deleted (HTTP 405).

```
status: Succeeded
task: __INTRINSIC_PowerShell__ | runAs: None | status: Succeeded
command:
$k='HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Lxss'; $d=@(); foreach($c in (Get-ChildItem $k -EA SilentlyContinue)){ $p=Get-ItemProperty $c.PSPath -EA SilentlyContinue; if($p.DistributionName){$d+=$p.DistributionName+'|'+$p.State} }; Write-Output ('D=' + ($d -join ',')); $f=@(Get-ChildItem C:\wsl\x -EA SilentlyContinue | Select-Object -First 6 -Expand Name); Write-Output ('XFILES=' + ($f -join ','))
```

**Scanner view: no key material, relay address or tunnel indicator found.**
