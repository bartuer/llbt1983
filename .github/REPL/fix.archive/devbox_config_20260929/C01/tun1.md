# C01 / `tun1`

Dumped 2026-09-29T16:07Z from `CPC-bazho-RP0DF` as `bazhou@microsoft.com`.

REDACTED before writing: PEM keys, relay IP, JWT/JWE, long base64,
password/secret/token assignments.  The unredacted body stays in the
service -- it cannot be deleted (HTTP 405).

```
status: Succeeded
task: __INTRINSIC_PowerShell__ | runAs: None | status: Succeeded
command:
$d=Join-Path $env:ProgramData 'ssh\fleet'; New-Item -ItemType Directory -Force -Path $d | Out-Null; $kp=Join-Path $d 'relay.key'; [IO.File]::WriteAllBytes($kp, [Convert]::FromBase64String('<<REDACTED long base64 blob>>')); icacls $kp /inheritance:r /grant 'SYSTEM:F' | Out-Null; Write-Output ('KEYFILE=' + (Test-Path $kp) + ',' + (Get-Item $kp).Length)
```

### Scanner findings

What a security scan sees in the RETAINED (unredacted) log.
Fingerprints identify *which* secret leaked without reproducing it.

| kind | what | size | sha256:16 |
|------|------|------|-----------|
| INDICATOR | `relay.key path` | 1 occurrence(s) | `-` |

`C01/tun1` is **DIRTY**. The body cannot be deleted (HTTP 405); see plan 23 item 7.1 for the route.
