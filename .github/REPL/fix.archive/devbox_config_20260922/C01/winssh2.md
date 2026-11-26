# C01 / `winssh2`

Dumped 2026-09-22T15:50Z from `CPC-bazho-RP0DF` as `bazhou@microsoft.com`.

REDACTED before writing: PEM keys, relay IP, JWT/JWE, long base64,
password/secret/token assignments.  The unredacted body stays in the
service -- it cannot be deleted (HTTP 405).

```
status: Succeeded
task: __INTRINSIC_PowerShell__ | runAs: None | status: Succeeded
command:
try { $r=Add-WindowsCapability -Online -Name 'OpenSSH.Server~~~~0.0.1.0' -EA Stop; Write-Output ('ADD=' + $r.RestartNeeded) } catch { Write-Output ('ADDERR=' + $_.Exception.Message.Substring(0,60)) }; $c=Get-WindowsCapability -Online -Name 'OpenSSH.Server*' -EA SilentlyContinue; Write-Output ('STATE=' + $c.State); $s=Get-Service sshd -EA SilentlyContinue; Write-Output ('SVC=' + $(if($s){$s.Status}else{'absent'}))
```

**Scanner view: no key material, relay address or tunnel indicator found.**
