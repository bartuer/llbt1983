# C01 / `wsl2`

Dumped 2026-09-22T15:50Z from `CPC-bazho-RP0DF` as `bazhou@microsoft.com`.

REDACTED before writing: PEM keys, relay IP, JWT/JWE, long base64,
password/secret/token assignments.  The unredacted body stays in the
service -- it cannot be deleted (HTTP 405).

```
status: Succeeded
task: __INTRINSIC_PowerShell__ | runAs: None | status: Succeeded
command:
$k='HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Lxss'; $n=@(); foreach($c in (Get-ChildItem $k -EA SilentlyContinue)){ $p=Get-ItemProperty $c.PSPath -EA SilentlyContinue; if($p.DistributionName){$n+=$p.DistributionName} }; $s=(Get-Service sshd -EA SilentlyContinue).Status; Write-Output ('D=' + $n.Count + ';WINSSHD=' + $(if($s){$s}else{'none'}))
```

**Scanner view: no key material, relay address or tunnel indicator found.**
