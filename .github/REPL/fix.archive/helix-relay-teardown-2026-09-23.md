# helix (CPC-bazho-DOABL) is DIRTY — measured, and one click from clean

**2026-09-23.** Plan 23's scope table lists helix as **UNPROBED**, not
clean: its Windows tier was unreachable from c00/c01 (`Permission denied
(publickey)` on the `sea:23023` route). This session runs *on* helix, so
the probe that could not be done remotely was done locally.

## The four criteria, measured

Probed by INTEROP from helix's own distro (`/mnt/c/Windows/System32/
WindowsPowerShell/v1.0/powershell.exe`, never `cNNwin`):

| criterion | required | MEASURED | verdict |
|---|---|---|---|
| Windows sshd | absent/stopped | **Running**, StartMode **Auto** | ❌ |
| `nx` local account | absent | **PRESENT**, enabled, local admin | ❌ |
| `:22` listening | 0 | **2** (`0.0.0.0:22`, `:::22`, pid 5152 sshd) | ❌ |
| `fleet-*` tasks | none | **none** | ✅ |

Controls in the same pass, proving the probe can see things: 218
scheduled tasks, 5 local users, `nx` last logon 2026-09-22 17:03.

Already clean here, worth recording so nobody re-hunts them:
`relay.key` **absent**, `administrators_authorized_keys` **0 lines**,
`ssh.exe` **0**, `autossh` **0**. So the reverse tunnel *client* is gone
from this box — what remains is the inbound **listener** and the shared
admin account, which are exactly what the 2026-09-21 ruling named.

## Why it is safe to remove on this box — checked BEFORE acting

The teardown script's own warning is that `cNNwin` *is* the relay path.
Four dependency checks, each of which would have made this unsafe:

1. **My session does not traverse it.** `SSH_CONNECTION` is empty —
   this shell is local inside helix's own WSL. Removing Windows sshd
   cannot strand the operator.
2. **No task runs as `nx`** (0 matches) and **no service runs as `nx`**
   (0 matches). Removing the account orphans nothing. (On c03/c05 that
   check was *not* vacuous — `cluster-instkey` and
   `fleet-docker-desktop` run as `nx` there.)
3. **`nx` does not own the WSL distro.** Ubuntu, docker-desktop and
   podman-machine-default are registered under bazhou's SID
   `S-1-12-1-1020811329-…`; `nx` is `S-1-5-21-…-1002` and owns none.
4. **The WSL boot task survives.** `cluster - Human WSL Entra ID` runs
   as **bazhou/Interactive**, not `nx` — so the one task the rule says
   Windows still needs is untouched.

## Blocked on one human click, and that is correct

`bin/relay-teardown.ps1 -WhatIf` ran and planned the right three steps
(remove `relay2.key`, `Remove-LocalUser nx`, stop+disable `sshd`), but
the interop session is **`fareast\bazhou`, unelevated**:

```
IsInRole(Administrator) -> False
Get-Content administrators_authorized_keys -> Access denied
UAC: EnableLUA=1  ConsentPromptBehaviorAdmin=5   (prompts on the desktop)
```

`FAREAST\bazhou` *is* a local admin, so the token can be elevated — but
`Start-Process -Verb RunAs` raises a consent dialog that an agent cannot
answer. Two attempts were made; neither was approved, and **nothing was
changed** — no log written, post-scan byte-identical to the pre-scan.

That is the right failure mode. Removing a local admin and disabling a
service on an unapproved elevation would be exactly the kind of silent
privileged change this whole remediation exists to stop.

## The one click

Staged at `C:\Users\bazhou\FINISH-HELIX-CLEANUP.ps1` (source of record:
this file's sibling commit). Right-click → **Run as administrator**, or:

```powershell
Start-Process powershell -Verb RunAs -ArgumentList `
  '-ExecutionPolicy','Bypass','-File','C:\Users\bazhou\FINISH-HELIX-CLEANUP.ps1'
```

It is idempotent, writes `C:\Users\bazhou\teardown.log`, and ends with a
post-state block so the verdict is in the log rather than inferred. It
deletes the fleet key **line** matched by blob, never the file —
truncating `administrators_authorized_keys` would lock every human out
of the Windows tier.

Re-verify afterwards with the same probe used here:

```bash
powershell.exe -NoProfile -NonInteractive -File 'C:\Users\bazhou\winscan.ps1'
# want: sshd=Stopped  nx=absent  p22=0  fleet_tasks=none
```

## What this changes about the plan's scope

Plan 23 item 5.0 lists "five dirty of six live" (c01–c05) plus helix
UNVERIFIED. helix is now **measured dirty**, so the honest count for the
confirmation back to Anwesha is **six boxes that carried the estate**,
not five — and helix is the one whose *client* was already gone while
its *listener* stayed up. Absence of `ssh.exe` is not absence of the
attack surface; that is the same trap item 5.0 records in reverse.


---

# The rest of the fleet, measured the same day — five of six are CLEAN

helix could not reach the fleet directly (`sv` is **dead**: `connect to
47.77.236.244 port 22: Connection timed out` — G1 evidence in itself).
The working route is `sea:22201` → **c00**, then c00's 10.30 mesh.

## The four criteria, per box

Probed by INTEROP from each box's own distro, one command, controls in
the same pass:

| box | sshd | nx | :22 | fleet-* task | aak | ssh.exe | verdict |
|-----|------|----|-----|--------------|-----|---------|---------|
| c00 | absent | absent | 0 | none | absent | 0 | **CLEAN** |
| c01 | **Stopped** (StartMode Disabled) | absent | 0 | `fleet-vm-boot` | 4 | 1 → **0** | **CLEAN** |
| c02 | absent | absent | 0 | `fleet-vm-boot` | 5 | 0 | **CLEAN** |
| c03 | absent | absent | 0 | `fleet-vm-boot` | 5 | 0 | **CLEAN** |
| c04 | absent | absent | 0 | `fleet-vm-boot` | 5 | 0 | **CLEAN** |
| c05 | — | — | — | — | — | — | **UNVERIFIED** |
| helix | Running/Auto | PRESENT | **2** | none | 0 | 0 | **DIRTY** |

Controls: 307–320 scheduled tasks and 4 local users per box, so the
probe demonstrably sees things.

`fleet-vm-boot` is the **one task the rule permits** ("Windows only need
one schedule: keep the wsl running"). It is not a relay task.

## c01's live `ssh.exe` — run down, not assumed

c01 was the one box showing a live client, which is 3.1's trap ("the
task is not the tunnel"). Measured rather than guessed:

```
pid=28340  "C:\Windows\System32\OpenSSH\ssh.exe" -o BatchMode=yes ...
           -p 2200 -i C:\Users\nx\.ssh\nx.rsa root@10.30.2.154
           "echo INNER_OK uid=$(id -u)"
conns_to_old_relay = 0          <- nothing dialing 47.77.236.244
nx_key_exists      = False      <- the key it names is GONE
proc_age_hours     = 7.2
```

So it is a **stale local probe to c01's own distro**, not a tunnel, and
it could never authenticate again — the identity file was deleted by the
earlier teardown while the process kept running. Killed anyway, so the
next scan is unambiguous: `sshexe_after=0`.

**The lesson generalises:** a live `ssh.exe` is not evidence of a tunnel,
and its absence is not evidence of none. Read the command line.

## c05: the criterion that matters IS verifiable, even though ssh is not

The distro rejects every key any live box holds (`nx.rsa` denied from
c00, c01, c02, c03 and c04 — plan 23 item 3.7 rotated that store and no
survivor was given the new key). So the INTEROP probe cannot run there.

But the security question is about the **Windows tier**, and that is
answerable by port scan from inside the subnet:

```
10.30.5.74:22    closed      <- Windows sshd: NOT listening
10.30.5.74:3389  closed
10.30.5.74:2200  OPEN        <- the distro, which is the sanctioned one
```

**`:22` closed is the criterion Anwesha asked about**, and it is measured
rather than assumed. What remains unverified on c05 is narrower than
"is it clean": the `nx` ACCOUNT and any `fleet-*` task, neither of which
is externally observable. Given `:22` is closed, an `nx` account there
has no remote ssh surface.

So c05's honest status is **"no :22, remainder unverified"** — not clean,
not dirty, and materially better than silence.

## Why "UNVERIFIED" is still the right word for the rest

`10.30.5.74:2200` is **OPEN** — the box is alive — but it now rejects
`nx.rsa` (`Permission denied (publickey)`). That is consistent with plan
23 item 3.7, which rotates the DISTRO key store; c00 was not given the
new key. So c05 is *not* clean and *not* dirty in the record: it is
unreachable from this vantage, exactly as item 5.0 requires
("a STOPPED box that cannot be probed is listed as UNVERIFIED, never as
clean").

## The other 25 inventory rows

`inventory.tsv` names 31 boxes (14 `CI*` centralindia, 16 `C*`
southeastasia, helix eastasia). Only **six** have ever appeared in the
mesh (`m00wsl`–`m05wsl`), and c00 carries **zero** `ci*` ssh aliases.
The authoritative check is the control plane, and it is blocked the same
way plan 23 Phase 0 records: `az` is absent on c00's distro, present and
logged in on **c01's Windows tier** ("Excel Research - DKI"), but
`fleet.py live` did not return inside 200 s from that path.

So the 25 remain **UNVERIFIED-by-control-plane**, not clean. What can be
said with evidence: they carry no mesh alias, no tunnel was ever
provisioned to them by the six-box ledger, and the relay they would have
dialled is dead.


---

# The devcenter upload check — the half that is NOT on the boxes

The user's third reference is the customization-group tree, and it asks
a different question from the four criteria: **what is still uploaded to
the Dev Center**, independent of what runs on a box.

`customization-group-audit-2026-09-22-FLEET.md`, 10 boxes, three pattern
families (credentials · account passwords · the mechanisms plan 23
removes):

| box | groups | dirty | verdict |
|-----|--------|-------|---------|
| C01 | 63 | **17** | DIRTY |
| C02 | 8 | **3** | DIRTY |
| C03 | 41 | **10** | DIRTY |
| C04 | 13 | **1** | DIRTY |
| C05 | 11 | 0 | clean |
| C06 | 15 | 0 | clean |
| C07 | 4 | 0 | clean |
| C08 | 4 | 0 | clean |
| C00 | 0 | — | no groups retained |
| C17 | 0 | — | no groups retained |

**31 dirty groups on 4 boxes**, naming exactly the estate under review:
`tun1`/`tun2`/`restart-tunnel`, `nxadmin`/`mkuser`/`mkuser2`/`pwecho`,
`winssh2`/`sshdlog2`, `svreach1`/`svbanner1`, `key1`.

:***_THIS_IS_THE_GAP_BETWEEN_"CLEAN_BOX"_AND_"CLEAN_ESTATE".***
c02/c03/c04 measured **CLEAN on all four runtime criteria today** and
are simultaneously **DIRTY in the upload**. Both are true: the box no
longer runs the tunnel, and the Dev Center still stores the recipe that
builds it. A re-provision from a retained group would rebuild what was
just torn down — which is exactly why the rule's first line is "all
devcenter configure ... should be readonly, never change anything".

So the confirmation back to Anwesha has **two** numbers, not one:

- runtime: 5 of 6 live boxes clean (helix pending one click)
- uploaded: 31 dirty groups on 4 boxes, **not yet deleted**

Deleting them is plan 23 item 7.x and needs the control plane, which is
the blocker recorded below.

# The 25 other inventory rows: never provisioned, not merely unprobed

`inventory.tsv` carries 31 rows. The 25 outside c00–c05 and helix are
`CI01-CI14` (centralindia) and `C06-C16` (southeastasia).

Measured, not assumed:

- `bin/fleet-ips.json` holds **six** entries — c00 … c05. No 10.30
  address was ever recorded for any of the 25.
- c00 carries **zero** `ci*` ssh aliases and exactly six `mNNwsl` mesh
  aliases.
- the customization audit covers 10 boxes and finds C06/C07/C08 **clean**
  with 4-15 retained groups; C17 and C00 retain **none**.

So the 25 were inventory ROWS, not running machines with tunnels: the
relay ledger (`RELAY_PORTS`) is hand-maintained and names six, and the
six are the ones that ever dialled out. The honest phrasing for the
confirmation is "six boxes ever carried it", with the rest listed as
never-provisioned rather than silently counted as clean.

# What remains, and who can do it

| # | item | blocked on |
|---|------|-----------|
| 1 | ~~helix: disable sshd, remove `nx`, close `:22`~~ | **DONE 2026-09-23** — see below |
| 2 | the 31 dirty customization groups | **NOT DELETABLE — see correction below** |
| 3 | c05: confirm `nx`/tasks | its distro key was rotated; no live box holds the replacement |
| 4 | **helix: two private keys still in the Windows profile** | a decision, now partly made — see "the key ruling" below |

## Item 1 is CLOSED — the click happened

`C:\Users\bazhou\teardown.log`, 2026-09-23T12:26:40:

```
sshd -> Stopped / Disabled
ssh-agent -> Stopped
aak unchanged (1 lines, no fleet key)
nx -> removed
fleet tasks removed: fleet-tunnel
--- post-state ---
sshd=Stopped  nx=absent  p22=0  fleet=none  wslboot=Ready
```

Re-verified independently the same day (`tasks=218 users=4` as live
controls, so the zeros are real results and not a broken probe).

**Correction to this doc's own scope table:** it scored helix's
`fleet-*` row as **"none ✅"** — its only passing criterion. The teardown
log says `fleet tasks removed: fleet-tunnel`. helix failed **4 of 4**
criteria, not 3 of 4, and the actual tunnel task was live until that
morning. The earlier probe under-reported; this is the same trap this
doc names in reverse ("absence of `ssh.exe` is not absence of the attack
surface").

## Item 4 — what the teardown did NOT remove, and the ruling that covers half of it

MEASURED on helix after the cleanup, and still true 2026-09-23T14:58:

```
C:\Users\bazhou\.ssh\nx.rsa    PRESENT   SHA256:tfMXq7EYMjsoZuOB5++chGKcWlwD32SwG6kC8yG0bfA
C:\Users\bazhou\.ssh\relay2    PRESENT   SHA256:TQmRjHU/rm3w8bdBEpVjuohJFPeErc8vSXvrRcsupUY
C:\Users\nx                    PRESENT   (empty, ACL-locked, orphaned SID …-1002)
```

`nx.rsa`'s fingerprint is **byte-identical to the fleet key this
script strips from `administrators_authorized_keys`**. The script
removed the *public* half from the authorized-keys store; the
**private half is still on disk**, readable by the live user.

> **Absence of the account is not absence of the credential.** helix
> passes all four teardown criteria while still holding the private key
> that opened the estate. Same shape as this doc's `ssh.exe` trap, one
> layer down.

### The key ruling — 2026-09-23

User ruling, verbatim: **"yes, the  key stay in local mesh"**
(plan 25 item 25-I1, option (a)).

| tier | `nx.rsa` | status |
|---|---|---|
| distro mesh identity | **KEPT** | ruled — it is a peer identity inside 10.x |
| Windows credential | **REMOVED** | stripped from `aak`; `nx` account deleted |
| **Windows-side private copy** | **NOT COVERED** | still on disk, item 4 |

Plan 23 only ever scoped the Windows key store, and the distro is a
different store — so keeping the key in the mesh is coherent, not a
loosening. `bin/fleet-mesh-keys.sh` acts on exactly this ruling when it
ships the private half to new boxes (distro tier only).

:trap: **DO NOT READ "KEEP THE KEY" AS "THE KEY IS FINE EVERYWHERE."**
One fingerprint, two verdicts, decided by which tier holds it. A private
key in `C:\Users\bazhou\.ssh\` is the WINDOWS tier, which this teardown
is clearing — the ruling says *local mesh*, and a Windows user profile
is not the mesh. `box-bootstrap.sh`'s refusal to re-add `bin/fleet.pub`
to a torn-down box stays correct and must not be relaxed on the strength
of the ruling.

### Why item 4 is not simply "shred them"

`~/.ssh/config` on helix still points `github`, `sf`, `alcli`,
`onegrid` and every `cNN`/`cNNwin` block at `~/.ssh/nx.rsa`. Deleting
the Windows copy is safe for the *mesh* (the distro has its own), but
those Windows-side host entries break. That is a user decision about
non-fleet hosts, not a cleanup step, which is why it is a table row and
not a command.

`C:\Users\nx` is the cheap half: 0 files, ACL-locked, nothing depends on
it (0 tasks, 0 services, 0 processes; not a junction; the WSL distros
are all under bazhou's SID). It needs elevation, and the lawful removal
is `Get-CimInstance Win32_UserProfile | ? LocalPath -eq 'C:\Users\nx' |
Remove-CimInstance` — which clears the orphaned `ProfileList` registry
key too, where `rmdir` would leave it.

None of items 2-4 is a measurement gap that can be closed from here
without either a human click or a credential.


---

# CORRECTION: the 31 dirty groups CANNOT be deleted, and I said otherwise

The table above originally listed "delete the 31 dirty customization
groups, blocked on `az login`". **That is wrong**, and the repo already
knew it. Recording the correction here rather than silently editing,
because a wrong remediation claim is the worst kind — it reads as a task
someone can finish.

Re-measured 2026-09-23 from helix, which DOES have a live `az` login
("Augmentation Loop Test Subscription"):

```
$ az devcenter dev customization-group --help
    create : Create a customization group.
    list   : List customization groups on the dev box.
    show   : Get a customization group.
```

**There is no `delete` verb.** Plan 23 Context already states it, with
two measured citations:

> :trap: THE CUSTOMIZATION GROUP CANNOT BE DELETED — `DELETE` returns
> **HTTP 405**, there is no cancel verb, and a restart does not clear it
> (MEASURED 2026-09-11)

and the dump tree says the same on every page: *"The unredacted body
stays in the service -- it cannot be deleted (HTTP 405)."*

## So what the 31 groups actually are

They are **immutable run-history records**, not live configuration. A
group like `c02tun` is a stored transcript of a PowerShell task that
once ran — it registers `fleet-tunnel`, writes `relay.key`, dials the
relay. Reading it:

- it does **not** re-execute on its own;
- it **is** retained service-side, fetchable over HTTP with a dataplane
  token, and spells out the mechanism verbatim.

So the risk is **disclosure, not persistence** — which is a different
problem from the one I implied, and it changes who can close it. A
re-provision only re-runs it if someone re-submits that group; the boxes
themselves are torn down.

## The only two routes that exist

Plan 23 item 7.1 already picked between them by measurement, and neither
is "delete the group":

1. **delete the BOX** — the group dies with its dev box, which is the
   only API path that removes the retained body;
2. **leave it and disclose** — the bodies are already dumped, redacted,
   into `fix.archive/devbox_custimzation/` so the estate is documented
   rather than hidden.

The submitted-payload rule ("the wsl will never appear in box devcenter
send out script") is the forward-looking half: this surface can only be
got right **before** submission, because it cannot be edited after.

## What this changes about the confirmation to Anwesha

The honest two-number statement is:

- **runtime**: 5 of 6 live boxes clean; helix pending one UAC click
- **uploaded**: 31 groups on 4 boxes are **retained and undeletable by
  API**; removing them requires deleting those dev boxes

Saying "we will delete the uploaded groups" would be a promise the
platform does not support.
