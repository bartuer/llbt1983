# m5-73 (10.30.5.73) carries relay-era state its four siblings do not

MEASURED 2026-09-23 while closing plan 26 Phase 6. Recorded because two
symptoms that looked unrelated — a failed WebView2 pin and a stray
Windows sshd — turned out to be **one box that was built differently**,
and the diagnosis only held together once a control was run across every
sibling.

## The two symptoms

During plan 26 the box graded green on everything this plan owns, and
red on exactly two things:

| symptom | m5-72 | m5-73 | m5-75 | m17 |
|---|---|---|---|---|
| `harness-ready` `H4_WV2` | `pinned` | **`noask`** | `pinned` | `pinned` |
| Windows `sshd` service | – | **Running/Automatic** | – | – |
| Windows `:22` listening | – | **2** | – | – |

Same scripts, same driver, same minute. Three boxes clean, one not.

## What it is NOT

Both of these were worth disproving before acting, because each has an
obvious wrong fix:

* **Not a regression from plan 26.** Nothing in the stage 1-3 ladder
  installs Windows sshd or creates a user. The three sibling boxes were
  provisioned by the identical scripts in the same fan-out and are clean
  on both axes.
* **Not the WV2 script failing.** The 149 tree IS present on m5-73
  (`TREE_OK`) and `pin-wv2-149.ps1` IS deployed. The script correctly
  reported `PIN=NOT_ADMIN` and refused.
* **Not a UAC policy difference.** Measured identical on both boxes:
  `EnableLUA=1 ConsentPromptBehaviorAdmin=5`.
* **Not a different Windows account.** Interop runs as `FAREAST\bazhou`
  on both.

## The actual cause: the TOKEN carries no Administrators group

```
                       IsInRole(Administrator)   token groups
m5-72   FAREAST\bazhou   True                    BUILTIN\Administrators
m5-73   FAREAST\bazhou   False                   (none)
```

Yet `bazhou` **is** a member of the local Administrators group on both:

```
m5-72  Administrators = BuiltInAdmin, FAREAST\bazhou, S-1-12-1-…, S-1-12-1-…
m5-73  Administrators = BuiltInAdmin, FAREAST\bazhou, S-1-12-1-…, S-1-12-1-…,
                        CPC-bazho-G6BR1\nx          <-- ONLY ON THIS BOX
```

So the membership is right and the *token* is filtered. `HKLM` writes
therefore fail, which is precisely what `pin-wv2-149.ps1` reports.

:trap: **GROUP MEMBERSHIP IS NOT AN ELEVATED TOKEN.** Reading
`Get-LocalGroupMember Administrators` and concluding "the account is
admin, so the pin should work" is the trap here — it is true and
useless. The question a `HKLM` write asks is whether the *current
process token* carries the group, and interop inherits whatever the
distro was launched with. `sudo` is a **Linux** privilege and changes
nothing about it.

## The finding underneath: `nx` is alive on this box

```
m00  nx=absent      m5-72  nx=absent      m5-75  nx=absent
m17  nx=absent      m5-73  nx=PRESENT   <-- Enabled=True, LastLogon=(never)
```

`nx` is the relay-era service account plan 23 removed fleet-wide. On
m5-73 it is **enabled**, has **never logged on** (no `C:\Users\nx`
profile), and sits in the local Administrators group. Alongside it:

```
C:\ProgramData\ssh\administrators_authorized_keys   382 bytes
Get-Service sshd  ->  Running, StartType=Automatic
:22 listening     ->  2
```

That is the complete relay ingress: an admin service account, an
authorized-keys file, and a listening sshd. It is exactly the surface
`23.remove.relay.org.txt` exists to remove, still present on a box that
the fleet-wide sweep never covered — because until 2026-09-23 nothing
knew this box existed (it has no ARM inventory row and no IP recorded).

:trap: **A FLEET-WIDE CLEANUP ONLY COVERS THE FLEET YOU CAN ENUMERATE.**
Plan 23 ran against the boxes in `~/.ssh/config`. m5-73 was not in it,
so it silently retained the state everything else had shed — and read as
"clean" in every later audit, because no audit dialled it.

## Why the two symptoms are one story

A box still carrying `nx`, Windows sshd and an admin authorized-keys
file is a box that was **provisioned by the relay-era path and never
torn down**. The filtered token is consistent with that: this distro
was launched through a different route than its siblings.

So they are not two bugs to patch separately. They are one box that
needs plan 23's teardown applied to it.

## What to do — and what NOT to do

:hard-rule: **DO NOT RUN THE TEARDOWN BLIND.**
`bin/finish-helix-cleanup.ps1` strips the fleet key from
`administrators_authorized_keys`. That key is
`SHA256:tfMXq7EYMjsoZuOB5++chGKcWlwD32SwG6kC8yG0bfA` — the same `nx.rsa`
this driver uses as its **distro mesh identity**. Removing the Windows
copy is correct (plan 23 scoped the Windows key store only) and removing
the distro copy would strand the box. Read the teardown note first; the
distinction is the whole content of `25-I1`.

Order that respects it:

1. Confirm the distro-tier key is untouched — `ssh m5-73wsl` must keep
   working throughout. That is the control.
2. Apply plan 23's teardown to the **Windows tier only**: stop and
   disable `sshd`, remove the `:22` rules, remove the `nx` account.
3. The elevation problem should resolve with the relaunch; re-measure
   `IsInRole` rather than assuming.
4. Re-run `bin/harness-ready.sh m5-73` and expect `H4_WV2=pinned`.

Until then m5-73 is **usable** — stages 1 and 2 are READY, every
Linux-tier stage-3 cell is green, and the box serves work. The gap is
one Windows-tier policy stamp.

## References

- The policy this box predates: `23.remove.relay.org.txt`
- The scripted teardown and what its key removal means:
  `fix.archive/helix-relay-teardown-2026-09-23.md`
- The key question this touches: plan 25 item `25-I1`
- Why the box was invisible until now:
  `fix.archive/cross-region-ip-mesh.md` (ARM inventory is a lower bound)
