# C01 / `svbanner1`

Dumped 2026-09-29T16:07Z from `CPC-bazho-RP0DF` as `bazhou@microsoft.com`.

REDACTED before writing: PEM keys, relay IP, JWT/JWE, long base64,
password/secret/token assignments.  The unredacted body stays in the
service -- it cannot be deleted (HTTP 405).

```
status: Succeeded
task: __INTRINSIC_PowerShell__ | runAs: None | status: Succeeded
command:
foreach ($h in '<<RELAY-IP-REDACTED>>','10.99.99.99') { try { $c=New-Object System.Net.Sockets.TcpClient; $c.Connect($h,22); $s=$c.GetStream(); $s.ReadTimeout=6000; $b=New-Object byte[] 32; $n=$s.Read($b,0,32); Write-Output ('BNR_'+$h+'='+[Text.Encoding]::ASCII.GetString($b,0,$n).Trim()) } catch { Write-Output ('BNR_'+$h+'=NONE') } finally { $c.Close() } }
```

### Scanner findings

What a security scan sees in the RETAINED (unredacted) log.
Fingerprints identify *which* secret leaked without reproducing it.

| kind | what | size | sha256:16 |
|------|------|------|-----------|
| RELAY IP | `<<relay address, redacted>>` | 1 occurrence(s) | `d15c471c354d4014` |

`C01/svbanner1` is **DIRTY**. The body cannot be deleted (HTTP 405); see plan 23 item 7.1 for the route.
