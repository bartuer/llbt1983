# C01 / `wslx1`

Dumped 2026-09-22T15:50Z from `CPC-bazho-RP0DF` as `bazhou@microsoft.com`.

REDACTED before writing: PEM keys, relay IP, JWT/JWE, long base64,
password/secret/token assignments.  The unredacted body stays in the
service -- it cannot be deleted (HTTP 405).

```
status: Succeeded
task: __INTRINSIC_PowerShell__ | runAs: None | status: Succeeded
command:
Add-Type -A System.IO.Compression.FileSystem; $d='C:\wsl\x'; Remove-Item $d -Recurse -Force -EA SilentlyContinue; [IO.Compression.ZipFile]::ExtractToDirectory('C:\wsl\u.appx',$d); $f=(Get-ChildItem $d -Filter '*.tar.gz' -Recurse | Select-Object -First 1); Write-Output ('TAR=' + $(if($f){$f.FullName + ',' + $f.Length}else{'none'}))
```

**Scanner view: no key material, relay address or tunnel indicator found.**
