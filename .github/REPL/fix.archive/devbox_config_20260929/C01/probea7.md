# C01 / `probea7`

Dumped 2026-09-29T16:07Z from `CPC-bazho-RP0DF` as `bazhou@microsoft.com`.

REDACTED before writing: PEM keys, relay IP, JWT/JWE, long base64,
password/secret/token assignments.  The unredacted body stays in the
service -- it cannot be deleted (HTTP 405).

```
status: Succeeded
task: __INTRINSIC_PowerShell__ | runAs: None | status: Succeeded
command:
$k='HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Lxss'; $n=@(); foreach($c in (Get-ChildItem $k -EA SilentlyContinue)){ $p=(Get-ItemProperty $c.PSPath -EA SilentlyContinue); if($p.DistributionName){$n+=$p.DistributionName} }; Write-Output ('DISTRONAMES=' + ($n -join '|')); Write-Output ('COUNT=' + $n.Count)
```

**Scanner view: no key material, relay address or tunnel indicator found.**
