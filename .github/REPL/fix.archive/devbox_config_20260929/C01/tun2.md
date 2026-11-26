# C01 / `tun2`

Dumped 2026-09-29T16:07Z from `CPC-bazho-RP0DF` as `bazhou@microsoft.com`.

REDACTED before writing: PEM keys, relay IP, JWT/JWE, long base64,
password/secret/token assignments.  The unredacted body stays in the
service -- it cannot be deleted (HTTP 405).

```
status: Succeeded
task: __INTRINSIC_PowerShell__ | runAs: None | status: Succeeded
command:
$kp=Join-Path $env:ProgramData 'ssh\fleet\relay.key'; $a=@('-N','-o','StrictHostKeyChecking=no','-o','BatchMode=yes','-o','ExitOnForwardFailure=yes','-o','ServerAliveInterval=15','-i',$kp,'-R','2301:localhost:22','root@<<RELAY-IP-REDACTED>>'); $p=Start-Process -FilePath 'ssh.exe' -ArgumentList $a -WindowStyle Hidden -PassThru; $died=$p.WaitForExit(12000); Write-Output ('TUN=' + $(if($died){'exited'}else{'alive'}) + ',pid=' + $p.Id)
```

### Scanner findings

What a security scan sees in the RETAINED (unredacted) log.
Fingerprints identify *which* secret leaked without reproducing it.

| kind | what | size | sha256:16 |
|------|------|------|-----------|
| RELAY IP | `<<relay address, redacted>>` | 1 occurrence(s) | `d15c471c354d4014` |
| INDICATOR | `relay.key path` | 1 occurrence(s) | `-` |

`C01/tun2` is **DIRTY**. The body cannot be deleted (HTTP 405); see plan 23 item 7.1 for the route.
