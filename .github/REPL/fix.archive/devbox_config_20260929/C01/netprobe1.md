# C01 / `netprobe1`

Dumped 2026-09-29T16:07Z from `CPC-bazho-RP0DF` as `bazhou@microsoft.com`.

REDACTED before writing: PEM keys, relay IP, JWT/JWE, long base64,
password/secret/token assignments.  The unredacted body stays in the
service -- it cannot be deleted (HTTP 405).

```
status: Succeeded
task: __INTRINSIC_PowerShell__ | runAs: None | status: Succeeded
command:
$r=@(); foreach ($u in 'https://mcr.microsoft.com/v2/','https://ardincubation.visualstudio.com','https://github.com') { try { $c=Invoke-WebRequest -Uri $u -UseBasicParsing -Method Head -TimeoutSec 15; $r += "$u=$($c.StatusCode)" } catch { $r += "$u=ERR" } }; Write-Output ('NET:' + ($r -join ';'))
```

**Scanner view: no key material, relay address or tunnel indicator found.**
