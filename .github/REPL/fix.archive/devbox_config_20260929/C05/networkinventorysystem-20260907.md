# C05 / `networkinventorysystem-20260907`

Dumped 2026-09-29T16:33Z from `CPC-bazho-RP0DF` as `bazhou@microsoft.com`.

REDACTED before writing: PEM keys, relay IP, JWT/JWE, long base64,
password/secret/token assignments.  The unredacted body stays in the
service -- it cannot be deleted (HTTP 405).

```
status: Succeeded
task: __INTRINSIC_PowerShell__ | runAs: System | status: Succeeded
command:
$c=Get-NetIPConfiguration|Where-Object{$_.IPv4DefaultGateway}|Select-Object -First 1;[pscustomobject]@{Computer=$env:COMPUTERNAME;Interface=$c.InterfaceAlias;IPv4=$c.IPv4Address.IPAddress;Prefix=$c.IPv4Address.PrefixLength;Gateway=$c.IPv4DefaultGateway.NextHop;DNS=$c.DNSServer.ServerAddresses}|ConvertTo-Json -Compress|Write-Output
```

**Scanner view: no key material, relay address or tunnel indicator found.**
