# C01 / `x64ext`

Dumped 2026-09-22T15:50Z from `CPC-bazho-RP0DF` as `bazhou@microsoft.com`.

REDACTED before writing: PEM keys, relay IP, JWT/JWE, long base64,
password/secret/token assignments.  The unredacted body stays in the
service -- it cannot be deleted (HTTP 405).

```
status: Succeeded
task: __INTRINSIC_PowerShell__ | runAs: None | status: Succeeded
command:
Add-Type -A System.IO.Compression.FileSystem; $s=(Get-ChildItem C:\wsl\x -Filter '*x64.appx' | Select-Object -First 1); if(-not $s){Write-Output 'NOX64'; exit}; $o='C:\wsl\x64'; Remove-Item $o -Recurse -Force -EA SilentlyContinue; [IO.Compression.ZipFile]::ExtractToDirectory($s.FullName,$o); $t=@(Get-ChildItem $o -Filter '*.tar.gz'); Write-Output ('SRC='+$s.Name+';TAR='+$(if($t){$t[0].Name+','+$t[0].Length}else{'none'}))
```

**Scanner view: no key material, relay address or tunnel indicator found.**
