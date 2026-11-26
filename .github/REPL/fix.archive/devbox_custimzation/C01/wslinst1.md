# C01 / `wslinst1`

Dumped 2026-09-22T15:50Z from `CPC-bazho-RP0DF` as `bazhou@microsoft.com`.

REDACTED before writing: PEM keys, relay IP, JWT/JWE, long base64,
password/secret/token assignments.  The unredacted body stays in the
service -- it cannot be deleted (HTTP 405).

```
status: Succeeded
task: __INTRINSIC_PowerShell__ | runAs: None | status: Succeeded
command:
$p = Join-Path $env:ProgramFiles 'WSL\wsl.exe'; New-Item -ItemType Directory -Force -Path C:\wsl | Out-Null; $ProgressPreference='SilentlyContinue'; $u='https://aka.ms/wslubuntu2204'; try { Invoke-WebRequest -Uri $u -OutFile C:\wsl\u.appx -UseBasicParsing; Write-Output ('APPX=' + (Get-Item C:\wsl\u.appx).Length) } catch { Write-Output ('APPXERR=' + $_.Exception.Message.Substring(0,50)) }
```

**Scanner view: no key material, relay address or tunnel indicator found.**
