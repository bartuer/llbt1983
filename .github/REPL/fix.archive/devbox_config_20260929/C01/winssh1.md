# C01 / `winssh1`

Dumped 2026-09-29T16:07Z from `CPC-bazho-RP0DF` as `bazhou@microsoft.com`.

REDACTED before writing: PEM keys, relay IP, JWT/JWE, long base64,
password/secret/token assignments.  The unredacted body stays in the
service -- it cannot be deleted (HTTP 405).

```
status: Succeeded
task: __INTRINSIC_PowerShell__ | runAs: None | status: Succeeded
command:
$c=Get-WindowsCapability -Online -Name 'OpenSSH.Server*' -EA SilentlyContinue; Write-Output ('CAP=' + $c.Name + ';STATE=' + $c.State); $s=Get-Service sshd -EA SilentlyContinue; Write-Output ('SVC=' + $(if($s){$s.Status}else{'absent'}))
```

**Scanner view: no key material, relay address or tunnel indicator found.**
