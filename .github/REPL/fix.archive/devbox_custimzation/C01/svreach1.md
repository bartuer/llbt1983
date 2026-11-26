# C01 / `svreach1`

Dumped 2026-09-22T15:50Z from `CPC-bazho-RP0DF` as `bazhou@microsoft.com`.

REDACTED before writing: PEM keys, relay IP, JWT/JWE, long base64,
password/secret/token assignments.  The unredacted body stays in the
service -- it cannot be deleted (HTTP 405).

```
status: Succeeded
task: __INTRINSIC_PowerShell__ | runAs: None | status: Succeeded
command:
$r = Test-NetConnection -ComputerName <<RELAY-IP-REDACTED>> -Port 22 -WarningAction SilentlyContinue; $f = Test-NetConnection -ComputerName 10.99.99.99 -Port 22 -WarningAction SilentlyContinue; Write-Output ('SV=' + $r.TcpTestSucceeded + ';CTRL=' + $f.TcpTestSucceeded)
```

### Scanner findings

What a security scan sees in the RETAINED (unredacted) log.
Fingerprints identify *which* secret leaked without reproducing it.

| kind | what | size | sha256:16 |
|------|------|------|-----------|
| RELAY IP | `<<relay address, redacted>>` | 1 occurrence(s) | `d15c471c354d4014` |

`C01/svreach1` is **DIRTY**. The body cannot be deleted (HTTP 405); see plan 23 item 7.1 for the route.
