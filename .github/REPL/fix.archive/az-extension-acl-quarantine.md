# One poisoned az extension breaks every az command — and the fix is a move

Found 2026-09-11 fixing plan-01 item 3.14 (`fleet ls` showed no POWER).
Root cause was a corrupted ACL on an Azure CLI extension directory. The
useful part is *why the obvious fixes fail* and *why a move succeeds*.

## Symptom

```
ERROR: [WinError 5] Access is denied:
  'C:\Users\bazhou\.azure\cliextensions\devcenter\devcenter-8.0.0.dist-info'
```

`fleet ls` renders the table with `-` in POWER because `ls()` catches the
dataplane failure and degrades to inventory-only. **That degrade is
correct** — the defect is upstream of it.

## It is not an auth problem

```
where az        -> C:\Program Files\...\CLI2\wbin\az.cmd
az account show -> bazhou@microsoft.com
```

`az` works; only the extension is unreadable. And the directory's **own
owner is denied**:

```
whoami                 -> fareast\bazhou
icacls ...dist-info    -> Access is denied
Get-Acl  ...dist-info  -> Attempted to perform an unauthorized operation
```

A directory whose owner cannot read its ACL is **corrupted/orphaned**,
not a permissions preference.

## Why the documented fixes fail

| attempt | result |
|---|---|
| `az extension remove --name devcenter` | rc=0 but `Failed to delete … [WinError 5]`; dir remains |
| `takeown /f … /r /d y` | `Access is denied` |

The second one is the interesting failure:

```
IS_ADMIN=False        IN_ADMIN_GROUP=True
```

The human **is** an administrator, but an **ssh session carries the
unelevated half of the UAC split token**. So any fix that needs elevation
is unavailable over ssh, no matter who you are. (Same wall as plan-01
item 9.17.)

## Two facts that decide the fix

1. **az enumerates EVERY directory under the extension root.** One
   poisoned sibling breaks unrelated commands. Here a *second* extension
   was also corrupt and was initially missed:

   ```
   [WinError 5] ... azure-devops\azure_devops-1.0.2.dist-info
   ```

2. **Renaming in place is not enough.** az still loads the renamed
   directory and warns:

   ```
   WARNING: Unable to load extension '_broken_devcenter: ...'
   ```

   It has to leave the root entirely.

## The fix — move, don't delete

**A rename/move needs write permission on the PARENT, not on the broken
child's ACL.** That is why it works unelevated when `takeown` and
`Remove-Item` do not.

```powershell
$root = "$env:USERPROFILE\.azure\cliextensions"
$quar = "$env:USERPROFILE\.azure\_cliext_broken"
New-Item -ItemType Directory -Path $quar -Force | Out-Null
Move-Item (Join-Path $root 'devcenter')     $quar -Force
Move-Item (Join-Path $root 'azure-devops')  $quar -Force
az extension add --name devcenter
```

Nothing is deleted, so it is reversible. Result:

```
fleet ls          -> 33 rows with a real POWER (Hibernated / Running)
fleet ls --quick  -> still renders, POWER '-', rc=0   (degrade intact)
```

## Three wrong turns, each of which looked like progress

1. **`AZURE_EXTENSION_DIR` override.** The extension installs cleanly to
   an alternate directory and `az extension list` even shows it — but az
   *still* enumerates the default root first and dies there. An override
   does not rescue a poisoned default.
2. **UNC working directory.** An ssh session's CWD is
   `\\wsl.localhost\Ubuntu\root`, which **cmd.exe refuses as a CWD**, so
   `az.cmd` fails before it runs. `fleet.py`'s generated `.cmd` already
   does `cd C:\` for exactly this reason; ad-hoc probes must too.
3. **Missing `--endpoint`.** A bare `az devcenter dev dev-box list`
   errors on its own (`Either an endpoint … should be set`). That is a
   missing argument, and it reads confusingly like the ACL bug.

## Rules

- **When a delete is refused, try a move.** Permissions on the parent and
  permissions on the child are different questions, and the tooling that
  needs elevation is usually attacking the child.
- **Never fix this by deleting `.azure`.** That destroys the interactive
  login the fleet cannot regenerate itself (R-IDENTITY).
- **Check every sibling, not the one named in the error.** az reports the
  first directory it trips on; a second broken one will surface only
  after you fix the first.
