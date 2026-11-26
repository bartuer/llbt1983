# C01 / `getrootfs1`

Dumped 2026-09-29T16:07Z from `CPC-bazho-RP0DF` as `bazhou@microsoft.com`.

REDACTED before writing: PEM keys, relay IP, JWT/JWE, long base64,
password/secret/token assignments.  The unredacted body stays in the
service -- it cannot be deleted (HTTP 405).

```
status: Failed
task: __INTRINSIC_PowerShell__ | runAs: None | status: Failed
command:
$ErrorActionPreference='Stop'; New-Item -ItemType Directory -Force -Path C:\wsl | Out-Null; $u='https://cloud-images.ubuntu.com/wsl/noble/current/ubuntu-noble-wsl-amd64-wsl.rootfs.tar.gz'; try { Invoke-WebRequest -Uri $u -OutFile C:\wsl\rootfs.tar.gz -UseBasicParsing -TimeoutSec 600; Write-Output ('DL=OK size=' + (Get-Item C:\wsl\rootfs.tar.gz).Length) } catch { Write-Output ('DL=ERR ' + $_.Exception.Message.Substring(0,80)) }
```

**Scanner view: no key material, relay address or tunnel indicator found.**
