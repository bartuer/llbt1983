# helix / `enabledevboxping-20260907`

Dumped 2026-09-29T16:07Z from `CPC-bazho-RP0DF` as `bazhou@microsoft.com`.

REDACTED before writing: PEM keys, relay IP, JWT/JWE, long base64,
password/secret/token assignments.  The unredacted body stays in the
service -- it cannot be deleted (HTTP 405).

```
status: Failed
task: __INTRINSIC_PowerShell__ | runAs: System | status: Failed
command:
$n="DevBox-ICMPv4-Echo-In";$r=Get-NetFirewallRule -Name $n -ErrorAction SilentlyContinue;if($r){Set-NetFirewallRule -Name $n -Enabled True -Direction Inbound -Action Allow -Profile Any;Set-NetFirewallAddressFilter -AssociatedNetFirewallRule $r -RemoteAddress 10.18.0.0/17,10.26.0.0/17,10.30.0.0/17}else{New-NetFirewallRule -Name $n -DisplayName "Dev Box ICMPv4 Echo (managed subnets)" -Direction Inbound -Action Allow -Protocol ICMPv4 -IcmpType 8 -Profile Any -RemoteAddress 10.18.0.0/17,10.26.0.0/17,10.30.0.0/17|Out-Null};Get-NetFirewallRule -Name $n|Select-Object Name,Enabled,Direction,Action|ConvertTo-Json -Compress|Write-Output
```

**Scanner view: no key material, relay address or tunnel indicator found.**
