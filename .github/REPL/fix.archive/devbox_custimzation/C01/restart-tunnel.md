# C01 / `restart-tunnel`

Dumped 2026-09-22T15:50Z from `CPC-bazho-RP0DF` as `bazhou@microsoft.com`.

REDACTED before writing: PEM keys, relay IP, JWT/JWE, long base64,
password/secret/token assignments.  The unredacted body stays in the
service -- it cannot be deleted (HTTP 405).

```
status: Succeeded
task: __INTRINSIC_PowerShell__ | runAs: None | status: Succeeded
command:
$t = Get-ScheduledTask -TaskName 'fleet-tunnel' -ErrorAction SilentlyContinue; Write-Output ('TASK=' + $t.State); Stop-ScheduledTask -TaskName 'fleet-tunnel' -ErrorAction SilentlyContinue; Start-ScheduledTask -TaskName 'fleet-tunnel' -ErrorAction SilentlyContinue; Write-Output ('AFTER=' + (Get-ScheduledTask -TaskName 'fleet-tunnel').State)
```

### Scanner findings

What a security scan sees in the RETAINED (unredacted) log.
Fingerprints identify *which* secret leaked without reproducing it.

| kind | what | size | sha256:16 |
|------|------|------|-----------|
| INDICATOR | `fleet-tunnel name` | 4 occurrence(s) | `-` |

`C01/restart-tunnel` is **DIRTY**. The body cannot be deleted (HTTP 405); see plan 23 item 7.1 for the route.
