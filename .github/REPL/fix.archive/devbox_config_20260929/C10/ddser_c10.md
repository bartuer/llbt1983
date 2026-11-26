# C10 / `ddser_c10`

Dumped 2026-09-29T16:07Z from `CPC-bazho-RP0DF` as `bazhou@microsoft.com`.

REDACTED before writing: PEM keys, relay IP, JWT/JWE, long base64,
password/secret/token assignments.  The unredacted body stays in the
service -- it cannot be deleted (HTTP 405).

```
status: Succeeded
task: __INTRINSIC_PowerShell__ | runAs: None | status: Succeeded
command:
$p='C:\Program Files\Docker\Docker\Docker Desktop.exe'; $e=Test-Path $p; $c='NA'; $v='NA'; if($e){$i=Get-Item $p; $c=$i.CreationTime.ToString('yyyyMMdd-HHmm'); $v=$i.VersionInfo.ProductVersion}; $s=Get-Service com.docker.service -ErrorAction SilentlyContinue; $st='ABSENT'; if($s){$st=$s.Status}; $g=@(Get-Process -Name 'Docker Desktop' -ErrorAction SilentlyContinue).Count; $o=(Get-CimInstance Win32_OperatingSystem).InstallDate.ToString('yyyyMMdd-HHmm'); Write-Output ('DDCENSUS ' + $env:COMPUTERNAME + ' exe=' + $e + ' ver=' + $v + ' created=' + $c + ' svc=' + $st + ' gui=' + $g + ' os=' + $o)
```

**Scanner view: no key material, relay address or tunnel indicator found.**
