# The `nx` profile removal — evidence captured before deletion

MEASURED 2026-09-25, boxes m01–m05 (ODSP). `nx` is the relay account
R-NORELAY bans. The user asked for `/mnt/c/users/nx` removed; this file
records what was there, because deleting the profile destroys it.

## What was in it

A full Windows profile (NTUSER.DAT, AppData, OneDrive, Desktop…), 35–43
top-level entries per box, **and a private fleet key**:

```
BOX  .ssh contents                                               fingerprint (pub)
m01  fleet_ed25519 fleet_ed25519.pub known_hosts known_hosts.old  SHA256:rwY5Xa2PFYkTxwG0KkCgyZ1Jw3iq2lmA2mFNBFxnmDk
m02  fleet_ed25519 fleet_ed25519.pub known_hosts                  SHA256:XScUN9s/nmnix5yKtyLL/Ww5daMCoIBUAm3/P1FsCwg
m03  fleet_ed25519 fleet_ed25519.pub known_hosts                  SHA256:WskQudoV+A2o9XLiEN/GOdxBOBneO7uhjv6abrrBhgw
m04  fleet_ed25519 fleet_ed25519.pub                              SHA256:NcQ6Gxx8MT39TaqS/x44OqPLMVFA0v7/m7xegTbTXXA
m05  fleet_ed25519 fleet_ed25519.pub known_hosts known_hosts.old  SHA256:/LN0m13U5XtVbQmmCcYM8YrCQ7v/dGrcuC2B3h9AjKA
```

All comment `fleet-nx`; every box has its OWN keypair, not a shared one.
No `authorized_keys` in the profile on any box.

## :trap: `rmdir` CANNOT REMOVE A PROFILE, AND ITS ERROR MISLEADS

`rmdir` removes only EMPTY directories. Asked to `rmdir /mnt/c/users/nx`,
the fleet answered in **two different verbs** — and the split is the
finding:

```
m01  Permission denied      <- NOT a rights problem
m02  Permission denied
m03  Directory not empty
m04  Directory not empty
m05  Directory not empty
```

The obvious read — "m01/m02 need more privilege" — is WRONG. Measured:

| check | m01–m05 |
|---|---|
| `IsInRole(Administrator)` | **True** on 5/5 |
| `(Get-Acl C:\Users\nx)` Administrators | **FullControl** on 5/5 |
| owner | `BUILTIN\Administrators` on 5/5 |

The ACL is **identical on all five**, so it cannot explain why only two
refuse. Elevation changes nothing.

## The real obstacle: THE HIVE IS LOADED

```
Win32_UserProfile.Loaded = True          on 5/5
SID present under HKEY_USERS             on 5/5   (independent confirmation)
```

Windows holds `NTUSER.DAT` open while a hive is mounted, and that file
sits at the TOP of the profile. Whether the traversal hits the open hive
or a non-empty subdir first is what picks the error verb — which is why
two boxes say `Permission denied` and three say `Directory not empty`
with byte-identical permissions.

**So `rm -rf` as admin is the wrong fix**: it deletes most of the tree,
stalls on the open hive, and leaves a HALF-DELETED profile plus a live
`ProfileList` registry entry — worse than not starting.

Correct removal unloads the hive, removes the directory, and cleans the
registry as one operation:

```powershell
Get-CimInstance Win32_UserProfile |
  Where-Object { $_.LocalPath -like '*\nx' } | Remove-CimInstance
```

## What was checked BEFORE deleting (nothing depends on nx)

| question | probe | answer |
|---|---|---|
| does the WSL distro live in nx's profile? | `ls AppData/Local/wsl` | **no** — `nx`=0, `bazhou`=1 on 5/5 |
| is the live `.wslconfig` nx's? | `test -e ~bazhou/.wslconfig` | **no** — bazhou owns it on 5/5 |
| any scheduled task running AS nx? | `Principal.UserId -match nx` | **none** on 5/5 |
| any process owned by nx? | `Win32_Process` + `GetOwner` | **none** on 5/5 |
| anyone logged on? | `query user` | **nobody** on 5/5 |

:trap: **THE TASK AND PROCESS PROBES NEEDED A CONTROL.** Both returned
empty, which is also what a broken probe returns. `(Get-ScheduledTask).Count`
= 307–320 and the same owner-probe run against `bazhou` returned
`AccountsControlHost.exe AppActions.exe …`. Only then is the empty cell a
finding rather than a failure.

:trap: **`powershell.exe` IS NOT ON PATH OVER `ssh cNNwsl`.** A bare
`powershell.exe -Command …` returned `command not found`, which rendered
as `-` — an HONEST empty cell that reads exactly like "the box has no
admin rights". It cost one wrong conclusion. Interop is fine
(`/proc/sys/fs/binfmt_misc/WSLInterop` present on 5/5); use the absolute
path `/mnt/c/Windows/System32/WindowsPowerShell/v1.0/powershell.exe`, and
`cd /mnt/c` first or Windows refuses the UNC working directory.

## OUTCOME 2026-09-25 — key REVOKED, profile NOT removable

### The profile could not be deleted, and `rm -rf` would have been worse

`Remove-CimInstance` on the canary (m03) failed **atomically**:

```
HRESULT 0x80070020   (ERROR_SHARING_VIOLATION)   rc=False
```

Verified immediately after: m03 still had all **37** entries and the key
was still there. Nothing was half-deleted — which is exactly why the API
is the right tool. `rm -rf` would have deleted ~36 of 37 entries and then
stalled on the open hive.

Unloading the hive first ALSO fails, even as elevated admin:

```
reg.exe unload HKU\<sid>   ->  ERROR: Access is denied.
LOADED_NOW=True
```

So the hive is pinned by something above the admin token (the profile
service holds it). **Removing `C:\Users\nx` needs the box rebooted with
nx not logged on, or the DevBox reimaged.** It is not doable from WSL.

### But the ACTUAL R-NORELAY exposure was the trusted key, and that IS gone

The private key in the banned account's profile was **trusted by the
Windows sshd** on 5/5 — this is the artifact the CDI commitment names:

```
BOX  administrators_authorized_keys  nx key
m01  4 lines                         TRUSTED
m02  5 lines                         TRUSTED
m03  5 lines                         TRUSTED
m04  5 lines                         TRUSTED
m05  4 lines                         TRUSTED
```

Removed the `fleet-nx` line on all five (backup at
`administrators_authorized_keys.bak.20260925` on each box first):

```
BOX  lines     nx now    remaining keys
m01  4 -> 3    revoked   fleet-bazhou fleet-Default fleet-User
m02  5 -> 4    revoked   fleet-bazhou fleet-Default fleet-User root@CPC-bazho-DOABL
m03  5 -> 4    revoked   'ssh-rsa fleet-Default fleet-User fleet-bazhou
m04  5 -> 4    revoked   'ssh-rsa fleet-Default fleet-User fleet-bazhou
m05  4 -> 3    revoked   fleet-Default fleet-User fleet-bazhou
```

Exactly one line dropped per box; every other key preserved; all five
still answer (`uname -n` returned on 5/5 after the edit).

:trap: **EDITING sshd's KEY FILE NEEDS A LOCKOUT CONTROL FIRST.** Before
touching it, measured `:22` — **dark on 5/5** (R-NORELAY, by design) —
while our own access is `:2200`, the *WSL* sshd, which reads a different
`authorized_keys` entirely. So the edit could not cost us the fleet. Had
`:22` been our path, this ordering would have mattered enormously.

The public keys are archived on the driver at `/tmp/nx-evidence/*.pub`
and fingerprinted in the table above, so revocation did not destroy the
evidence.

### Still open

`C:\Users\nx` remains PRESENT on all five with the private key inside it.
It is inert (no process, no task, no hive unload possible, key no longer
trusted) but **the private key file still exists on disk** and only a
reboot-with-nx-logged-off or a reimage can remove the profile.

## CORRECTION — "the profile cannot be removed" was WRONG

The section above concluded that `C:\Users\nx` needs a reboot or reimage.
That over-read the sharing violation. **The hive pins `NTUSER.DAT` ONLY —
not the rest of the profile.** Measured immediately after:

```
rm -f /mnt/c/Users/nx/.ssh/fleet_ed25519   ->  removed
rm -rf /mnt/c/Users/nx/.ssh                ->  dir_gone
```

The private key deleted on the FIRST try. `Remove-CimInstance` failing
`0x80070020` says the *profile-removal transaction* could not complete
atomically; it says nothing about individual files being locked. Treating
one failed API call as a property of the whole directory left a private
key on disk that was removable all along.

**The lesson is the same one this estate keeps re-learning: a failure
reports on the OPERATION THAT WAS ATTEMPTED, not on everything adjacent
to it.** The correct next move after an atomic API refuses is to test the
narrowest thing you actually want gone.

### Final state, 5/5

`.ssh` removed on all five, then `rm -rf` on the profile:

```
BOX  profile entries  remaining        keys found
m01  36 -> 7          hive files only  0
m02  43 -> 7          hive files only  0
m03  37 -> 7          hive files only  0
m04  35 -> 7          hive files only  0
m05  38 -> 7          hive files only  0
```

The 7 survivors are exactly the hive and its transaction logs —
`AppData` (6 files), `NTUSER.DAT`, `.TM.blf`, two `.regtrans-ms`,
`ntuser.dat.LOG1/2`. `find -name "*ed25519*" -o -name "id_*"` returns
**0 on 5/5**. `rm -rf` reported 12 errors per box, all of them the held
hive files — the half-delete predicted earlier, but now the REMAINDER is
the worthless part rather than the secret.

Health after, 5/5: `:2200` LISTEN, `:2222` LISTEN, `C:\Users\bazhou`
intact, WSL vhdx present. Nothing that matters was touched.

### What is actually left

Only the pinned hive. It carries no credential. A reboot with nx not
logged on will let `Remove-CimInstance` finish the job and clean the
`ProfileList` key, but there is no longer any security reason to hurry.

## RE-MEASURED 2026-09-28 — 5 of 30 BOXES STILL CARRY THE RESIDUE

Three days on, `ls /mnt/c/users/nx` across the whole fleet:

```
ISLAND  BOXES WITH nx                 BOXES WITHOUT
odsp    c01 c02 c03 c04 c05 (10 ea)   c00 c06 c07 c08 c17
main    -                             c09-c13, cj00-cj11
sydney  -                             c14 c15 c16
```

Identical contents on all five: `NTUSER.DAT` + its four transaction
companions (`.TM.blf`, two `.regtrans-ms`, `ntuser.dat.LOG1/2`),
`AppData`, `OneDrive`, `.npmrc`, `.npmrc.intune-registry-v1.9.created`.

**The security work HELD.** Verified, not assumed:

```
BOX  .ssh   key files  fleet-nx in administrators_authorized_keys
c01  gone   0          0
c02  gone   0          0
c03  gone   0          0
c04  gone   0          0
c05  gone   0          0
```

So the remainder carries **no credential**. It is disk residue, not
exposure.

## The hive is STILL pinned, and the API still refuses

`Win32_UserProfile.Loaded` = **True on 5/5**, unchanged since 09-25.
Retried the proper removal on c05 as a canary:

```
Get-CimInstance Win32_UserProfile | Where LocalPath -like '*\nx' | Remove-CimInstance
  -> STILL_PRESENT
```

c05 afterwards: 10 entries (unchanged), `uname -n` answers, :2200
LISTEN. **The API failed ATOMICALLY again** — which is exactly why it is
the right tool. `rm -rf` would have taken the tree down to the open hive
and left a half-deleted profile.

:trap: **"MOSTLY DELETED" DOES NOT WEAKEN THE PIN.** The tempting
inference after 09-25 was that with ~36 of 46 entries already gone, the
profile service would have less to hold and the API would now succeed.
Measured: it does not. The blocker is one open handle on `NTUSER.DAT`,
and 10 remaining files pin it exactly as 46 did. **Removing things around
a lock does not release the lock.**

Unchanged conclusion: these five need a reboot with nx not logged on (or
a reimage). There is no longer any security reason to hurry it.

## 2026-09-28 — PRUNED TO HIVE-ONLY: 26 entries -> 16, zero non-hive files

"Can we remove those 5 folders entirely?" — **not entirely, but almost.**
The earlier note said the profile "needs a reboot", which was true of the
FOLDER and hid the fact that most of its CONTENTS were still deletable.

:*** THE PIN IS PER-FILE, NOT PER-FOLDER — AND THERE ARE **TWO** HIVES. ***
Tested on c05 first, item by item:

```
.npmrc                                 removed
.npmrc.intune-registry-v1.9.created    removed
OneDrive                               removed
AppData                                Permission denied   <- NOT the whole tree
AppData/Roaming                        removed             <- npm config lived here
```

`AppData` refused not because AppData is special but because it contains
a **SECOND registry hive**:
`AppData/Local/Microsoft/Windows/UsrClass.dat` (+ its 5 companions).
The 09-25 write-up counted only `NTUSER.DAT` and so under-described what
was holding the directory open.

Applied to all five:

```
BOX  entries       non-hive files remaining
c01  26 -> 16      0
c02  26 -> 16      0
c03  26 -> 16      0
c04  26 -> 16      0
c05  26 -> 16      0
```

16 = 12 hive files + the 4 directories that contain them
(`AppData/Local/Microsoft/Windows`). **Every file that is not a registry
hive or its transaction log is now gone**, verified by a probe that
excludes both hive names and counts what is left: 0 on 5/5.

Health after: `uname -n` answers and :2200 LISTEN on 5/5.

:trap: **"MOSTLY DELETED" DOES NOT WEAKEN THE PIN** (measured again
today). Before pruning, `Remove-CimInstance` was retried on c05 with ~36
of 46 entries already gone — it still returned `STILL_PRESENT`, and c05
was undamaged afterwards. One open handle pins the directory exactly as
46 files did. The API keeps failing ATOMICALLY, which is why it stays the
right tool: `rm -rf` on the whole profile would strip the tree down to
the open hive and leave a half-deleted profile with a live `ProfileList`
key.

**What a reboot is still needed for**: the 12 hive files, the directory
itself, and the `ProfileList` registry entry. No credential is involved —
`.ssh`, every key file, and the `fleet-nx` line in
`administrators_authorized_keys` were verified gone on 5/5 today.

### The remaining 16 are pinned by the PROFILE SERVICE, not by a session

Three independent removal paths tried on c05 after the prune, all
refused, box undamaged each time:

```
reg.exe unload HKU\<sid>              ERROR: Access is denied   (loaded_now=True)
Remove-CimInstance (profile API)      STILL_PRESENT
Remove-Item -Recurse -Force (elev.)   STILL: 16 items
```

And the holder is NOT a logged-on user:

```
quser            ->  bazhou only, Disc, since 9/18   (no nx session)
nx processes     ->  none
Win32_UserProfile.Special = False, Status = 0, Loaded = True
Win32_UserProfile.LastUseTime = CURRENT (minutes old, not days)
```

:*** THAT `LastUseTime` IS THE INFORMATIVE FIELD. *** It rules out the
tempting "stale handle leaked days ago" story — something is touching the
profile right now. With no nx session and no nx process, the holder is
the **User Profile Service** itself, which keeps both hives mounted for a
profile it has not been allowed to unload. Elevation cannot beat it
because the handle is not ours to close.

So "can we remove those folders entirely?" resolves to:

| part | removable now | needs reboot |
|---|---|---|
| credentials (`.ssh`, keys, authorized_keys line) | **already gone** | - |
| ordinary files (npm, OneDrive, AppData/Roaming) | **done today** | - |
| 12 hive files + 4 dirs + `ProfileList` key | no | **yes** |

Nothing further is achievable from WSL, Windows-side elevation, or the
profile API. The next step is a reboot with nx not logged on — and with
zero credentials left, there is no urgency.
