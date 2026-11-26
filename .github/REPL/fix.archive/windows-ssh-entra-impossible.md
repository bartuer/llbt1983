# Windows sshd + Entra ID: not hard — *impossible*. Stop trying.

Searched the whole commit history (9 commits), the session store (120 days,
no prior solution), and the upstream project. The conclusion is not "we
haven't found the trick yet". There is no trick.

## The root cause, in one sentence

**Windows OpenSSH authenticates by generating a Service-for-User (S4U)
token to impersonate the user, and Windows cannot generate an S4U token for
an Entra-only account.**

Tracked upstream as [`Win32-OpenSSH#1787`](https://github.com/PowerShell/Win32-OpenSSH/issues/1787),
open, no fix as of 2026.

That single fact explains every symptom this repo hit independently:

| symptom                                             | measured                                            | same cause                           |
|-----------------------------------------------------|-----------------------------------------------------|--------------------------------------|
| `ssh -l 'FAREAST\bazhou'`                           | `Invalid user`                                      | no S4U token → no user to map        |
| `ssh -l 'AzureAD\bazhou'`                           | `Invalid user`                                      | ditto — the prefix is not the issue  |
| `Register-ScheduledTask -LogonType S4U`             | `Access is denied`                                  | **the same S4U call, refused**       |
| `New-ScheduledTaskPrincipal 'bazhou@microsoft.com'` | `No mapping between account names and security IDs` | not resolvable as a principal at all |

I found the S4U wall twice from opposite directions — via sshd and via Task
Scheduler — before knowing they were one wall.

## What the box actually is

```
AzureAdJoined = YES      DomainJoined = NO      Domain = WORKGROUP
sshd          = OpenSSH_for_Windows_9.5p2
AuthorizedKeysCommand = (unset)     AADSSHLogin extension = absent
```

**Entra-joined, not AD-joined.** That distinction is the whole story:

- a **hybrid-joined** box (on-prem AD synced to Entra) *can* authenticate
  the on-prem account over ssh — there is a real DC and a real S4U path;
- a **cloud-only Entra** box cannot, for any username form.

Six forms tested locally on the box, so proxy mangling cannot be blamed:

```
bazhou · FAREAST\bazhou · AzureAD\bazhou · azuread\bazhou
AzureAD\FAREAST\bazhou · bazhou@microsoft.com     ->  Invalid user
nx (local SAM)                                    ->  Accepted publickey
```

## Traps that cost time here

**The client error lies; read the server log.** `AzureAD\` forms return
`Permission denied (publickey,...)` to the *client*, which reads as "the
name resolved, the key was wrong". The sshd log says `Invalid user` — the
name never resolved and no key was ever examined. **Always read
`Get-WinEvent -LogName OpenSSH/Operational`**, not the client message.

**A principal that FORMS is not a principal that WORKS.**

```powershell
New-ScheduledTaskPrincipal -UserId 'FAREAST\bazhou' -LogonType S4U
  -> PRINCIPAL_OK=FAREAST\bazhou       # looks like success
Register-ScheduledTask ... -Principal $pri
  -> Access is denied.                 # the actual verdict
```

Stopping at the first line reports a working path that does not work.
**Registration is the test, not construction.**

## What to do instead

Do **not** keep looking for a fourth mechanism. Three are closed and the
fourth does not exist upstream. Use the split that already works:

| work touches | runs as | why |
|---|---|---|
| ssh, WSL, docker, git, filesystem | **`nx`** (local SAM) | resolvable, S4U-capable, no DC needed |
| Excel, Office.js/WOPI, OneDrive, Graph, ADO | **the human**, in their own session | only a person holds an Entra identity |

Bridge them with **artifacts, never identity**: the human signs in once,
interactively; the resulting token/credential/rootfs is copied where the
fleet account can read it. That is exactly how the GHCP credential was
solved — one device-code login, then `scp` to N boxes.

For the WSL half specifically, the human's session is unavoidable
(`HKCU\...\Lxss` only loads at logon). Stage everything the fleet can, then
hand them **one command** — `bin/provision-human.ps1`.

## If Entra ssh is ever genuinely required

None of these are free; all are outside this repo's control:

1. **Hybrid-join the boxes** (on-prem AD + Entra Connect) — the only path
   that makes Windows sshd work with a corporate identity.
2. **RDP instead of ssh** — Entra login *is* supported for RDP on current
   Windows, unlike ssh.
3. **Azure Arc + the Entra login extension** — enables Entra auth, but for
   **RDP**, not ssh.
4. **Wait for `Win32-OpenSSH#1787`** — open with no timeline.

Options 1–3 are Dev Box image / tenant decisions, not something a
provisioning script can reach.

## The FOURTH mechanism, tested 2026-09-09: Dev Center REST `runAs: User`

Worth a retry rather than a citation, because the original finding
("`runAs: User` parks in `WaitingForUserSession` forever") was measured
with **nobody logged on**. If a human session existed, the premise changed.

It did exist — and it still fails:

```
quser  ->  bazhou  SESSIONNAME=(none)  ID=2  STATE=Disc  LOGON 9/8 4:53 PM
explorer.exe running as bazhou        -> True
fleet run --run-as User               -> STATUS=WaitingForUserSession
```

**A DISCONNECTED session is not enough.** Dev Center's `runAs: User` needs
an interactive, *connected* session to attach to; an RDP session left in
`Disc` state does not satisfy it. So REST joins the other three closed
mechanisms — it is not a way around the per-user WSL boundary.

## A measurement error worth keeping

I reported "no bazhou distro on C01" from a recursive scan that used
`-Depth 6`. The distro was there:

```
C:\Users\bazhou\AppData\Local\wsl\{c05f5154-...}\ext4.vhdx  1.83GB  09-08 03:51
```

A depth-limited search that finds nothing is **not** evidence of absence.
When probing for a per-user artifact, either search unbounded or state the
depth alongside the negative result. The correct cheap probe is the
directory itself, which is also ~100x faster than a recursive scan:

```powershell
Test-Path "C:\Users\<u>\AppData\Local\wsl"      # C02: none, C01: present
```
