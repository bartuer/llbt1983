# Three relay artifacts the teardown plan never removes — and the test that passes anyway

MEASURED 2026-09-22 by scanning the 162 uploaded customization groups in
`fix.archive/devbox_custimzation/` (10 boxes) against the removal targets in
**`.github/REPL/23.remove.relay.org.txt`** — the LIVE plan, not the stale
snapshot of the same name under `fix.archive/` (see the correction note
below). Nothing was changed on any box; this is a read of the dumped
artifacts plus the plan.

## The question

Plan 23 removes four coupled mechanisms — `fleet-tunnel`, `relay.key`, the
`nx` local admin, Windows sshd — each with exactly one owner in `bin/`. The
question asked here was narrower and better: **what do the UPLOADED artifacts
show being created that the teardown does not reverse?**

Answer: three things. All three are invisible to `git grep`, and — the part
that matters — **all three survive the plan's own acceptance tests green.**

## GAP 1 — `cluster-instkey`, a second scheduled task the census cannot see

```powershell
Register-ScheduledTask -TaskName 'cluster-instkey' -Action $a -Trigger $t \
  -User 'nx' -RunLevel Highest -Force
```
[`devbox_custimzation/C03/tk1789189903.md:13`, re-registered by
`C03/t21789190025.md:13`]

Item 3.4's census greps `Get-ScheduledTask | Where TaskName -like 'fleet-*'`
and asserts it returns *"exactly `fleet-wsl-boot`, and nothing else"*.

**`cluster-instkey` does not match `fleet-*`.** So the box keeps a registered
task AND passes the test that exists to prove it does not. Worse, it runs
`-User 'nx'` at `-RunLevel Highest`, so 3.3's `Remove-LocalUser -Name nx`
leaves it **orphaned rather than removed** — a task whose principal no longer
exists is still a task.

What it does: writes `instkey.ps1`, which runs
`wsl -d Ubuntu -u root -- bash -c "... cat /mnt/c/Windows/Temp/fleetkey.pub
>> /root/.ssh/authorized_keys ..."`. It is a **key re-installer on a timer**.

Fix: grade every non-inbox task, not a glob —
`Get-ScheduledTask | Where TaskPath -notlike '\Microsoft\*'` — and name
`cluster-instkey` in 3.2's unregister list.

## GAP 2 — the key lands in the DISTRO store, which no item cleans

Four C03 groups append a public key to `/root/.ssh/authorized_keys` **inside
WSL**:

[`C03/ik1789189637.md:13`] · [`C03/kk1789189804.md:13`] ·
[`C03/st1789189850.md:13`] · [`C03/tk1789189903.md:13`]

Every plan item targets `administrators_authorized_keys` (the Windows store).
G2 is worded against that file alone.

The plan **already knows the two stores are different** — Context, line 238:
*"distro sshd authenticates `root` against `/root/.ssh/authorized_keys`, which
is a different store entirely"*. But it says so only to warn against deleting
`~/.ssh/nx.rsa` by accident. No item ever cleans the distro side.

Why this is the one that actually matters: **3.4 deliberately leaves :2200
open** (its own `:test_tool:` asserts `<pilot-ip>:2200` is still OPEN as the
control). So the distro copy is simultaneously untouched and reachable. G2 can
report success while the fleet key still authorises a login.

## GAP 3 — 18 files in `C:\Windows\Temp`, two carrying key material

`rg -c 'Windows.Temp' .github/REPL/23.remove.relay.org.txt` → **0** (before this work). The plan never mentions
the directory.

Key-bearing (inline `ssh-rsa` blob, world-readable path):
- `k.txt` [`C03/kk1789189804.md:13`]
- `fleetkey.pub` [`C03/st1789189850.md:13`]

Mechanism-bearing: `instkey.ps1`, `instkey.sh` (GAP 1's installer),
`mktun.ps1`, `provision.ps1`.

Probes: `boot`, `c4chk`, `chk2`, `cmp`, `fix3`, `fix4`, `mk2`, `post`,
`run1b`, `sess`, `sys`, `vt`.

A public key is not a secret, but it is the **indicator** the investigation's
endpoint detection keys on — leaving it is leaving evidence of the mechanism
we just reported as removed. `instkey.*` is the real hazard: a working
installer that re-authorises the key if anything re-runs it.

## Why `git grep` is blind to all three

This is plan 23's own G4-vs-G5 split, one level deeper than G5 accounts for.
G5 is scoped to *"the uploaded customization artifacts carry no relay"* —
i.e. the retained LOGS. But these three are the **run-time residue those logs
created on the boxes**: a registered task, an appended line, and files on disk.

```
rg -c cluster-instkey bin/ .github   -> 0      (never committed)
rg -ci 'read-?only'   23.remove...   -> 0
rg -c  'Windows.Temp' 23.remove...   -> 0
```

They were ad-hoc REST submissions, never in the repo. So **Phase 7.2's repo
scan can read `65 -> 0` while all three persist**, and so can the other three
surfaces it lists (`~/.ssh/config`, each box's `/workspace/cluster`, the
Windows tier's four `fleet-*` queries). A fifth surface — a per-box
Windows+distro artifact scan — is required.

## Cross-check against the hard-rule doc

`remove_windows_relay_nx_schedule_hard_rule.md` lists the user's rules under
*"delete stuff (make it a rule)"*. Two never made it into the plan:

| hard rule | in plan? |
|---|---|
| all relay key / account / schedule; stop Windows ssh | yes — Phase 3 |
| Windows needs exactly one schedule | graded as `fleet-*` only → GAP 1 passes |
| **"fleet.py should be READONLY, never change anything"** | **no** — 0 hits |
| **"move fleet-wsl ssh related stuff out"** | **no** — 0 hits |
| delete fleet-tunnel; C00 is the test box | yes — 3.2 / Phase 4 |

The read-only clause is the one that stops the leak **recurring**. Every
finding in items 7.4/7.5 arrived as a `v_run` submission, and each submission
is a permanent log (`DELETE` → HTTP 405, no cancel verb). A rule that forbids
the tunnel while leaving the SUBMIT path open just schedules the next audit.

## Weaker signal, recorded so nobody over-reads it

`stage1b` also appears outside the plan, but ONLY inside a read-only probe:
`Get-ScheduledTask -TaskName *stage1b*` [`C03/chk1789167651.md:13`]. That is
evidence a task by that name once existed — **not** proof one is registered
now. It belongs in a census query, not a teardown item. (Same discipline as
3.2's `0x800710E0` trap: do not infer state from a query's shape.)

## GAP 4 (found on the second pass) — a cleartext password, marked "clean"

The first pass chased relay artifacts. A full census of every
state-MUTATING verb in the dump found a second credential class the plan
does not track at all.

**The `nx` account password is in cleartext in FOUR retained groups**, and
every one of them carries the footer *"Scanner view: no key material, relay
address or tunnel indicator found"* — a false clean, which
`customization-dump.sh`'s own header calls "the worst output this tool can
produce".

- [`devbox_custimzation/C01/pwecho.md:13`] is the worst: it runs
  `Write-Output ('PW=' + $p)`, i.e. it **prints the password into the
  retained log at runtime**. The value is in the service's copy no matter
  what the script text looks like.
- also `C01/mkuser.md`, `C01/mkuser2.md`, `C01/nxadmin.md`.

**Root cause — the redactor is keyword-anchored.**
[`bin/customization-dump.sh:105`] fires only when a keyword precedes the
value:

```sed
s/(password|pwd|secret|token|key)([":= ]+)[^",;[:space:]]{8,}/\1\2<<REDACTED>>/Ig
```

The password is assigned to a **bare variable** (`$p='...'`,
`ConvertTo-SecureString '...' -AsPlainText`), so nothing matches. Verified
by running that exact `sed` over the line: **output unchanged**.

Why it matters beyond the leak: 5.3 rotates `nx.rsa` and 7.4 found a PEM
key, but **nothing rotates the nx PASSWORD**. Deleting the account (3.3)
does not invalidate a password that may be reused elsewhere, and the log is
undeletable (405). Raised as `23-I3` because the blast radius — was it
reused? — is a human question, not a task.

## The mutation census — the scoping fact the gap list was missing

Every state-mutating verb in the dump, with the box that ran it
(read-only `Get-*`/`Write-Output` probes excluded):

| verb                   | n  | boxes                  |
|------------------------|----|------------------------|
| New-NetFirewallRule    | 16 | all 10 — ICMP ping only, NOT ours |
| Set-Content            |  7 | C01 C03 C04 C06        |
| Start-Service          |  6 | C01 C02                |
| Set-Service            |  5 | C01 C02                |
| New-Item               |  5 | C02 C03                |
| New-LocalUser          |  4 | C01 C02                |
| Add-LocalGroupMember   |  4 | C01 C02                |
| Register-ScheduledTask |  3 | C02 C03                |
| Add-WindowsCapability  |  2 | C01 C02                |

**The mutation surface is two boxes wide, not ten.** C01/C02 created the
account and sshd; C03 registered `cluster-instkey` and wrote the key files;
C02 wrote `relay.key`. C04–C08/C17 mutated nothing except the ICMP rule.

Group health: 133 Succeeded · 25 Failed · **1 NotStarted**
(`C06/base1789893203` — a stale queued group that blocks later work on that
box).

**The 16 ICMP rules are a trap in the other direction.** They are
`DevBox-ICMPv4-Echo-In` from `enabledevboxping*`, submitted by another team.
The correct action is *no action* — and that needs to be written down, or
the next census-runner "cleans up" 16 firewall mutations and deletes another
team's rule from a shared box.

## What was changed in the plan

:warning: **A WRONG-FILE CORRECTION IS PART OF THIS RECORD.** The first two
passes edited `.github/REPL/fix.archive/23.remove.relay.org.txt`, which is a
**stale SNAPSHOT** of plan 23 captured by plan 24's commit `c3c995b` — not
the live plan. The canonical, actively-maintained doc is
`.github/REPL/23.remove.relay.org.txt` (PATH A / PATH B structure, item
7.1b, `fleet-vm-boot`), and it carried **none** of these findings. The
snapshot has been restored to its committed state, plan 24's two `(link …)`
cross-references were repointed at the live plan, and every item below now
lives in the canonical doc under its real numbering.

All findings land in the LIVE plan as:

- **3.4** — the `:***_THE_fleet-*_GLOB_IS_THE_WRONG_GRADER…:` note. The
  canonical 3.4 had the identical glob bug, so `cluster-instkey` passed
  there too.
- **3.6 (new)** — unregister `cluster-instkey`, with the ordering warning
  that it must precede 3.3's `Remove-LocalUser` or be asserted after
  (the task runs *as* `nx`).
- **3.7 (new)** — cut the fleet key from the distro `authorized_keys`.
- **3.8 (new)** — delete the 18-file `C:\Windows\Temp` residue.
- **Phase 3 counter** — `[0/5]` → `[0/8]`.
- **7.4 (new)** — rotate the `nx` password.
- **7.5 (new)** — fix the redactor *and* its false-clean footer.
- **7.6 (new)** — `bin/artifact-verify.sh`: 8 assertions, each with a
  measured BEFORE and a positive control, mutation-tested before trusted.
- **7.7 (new)** — leave the ICMP rule alone, recorded so it is not
  re-litigated.
- **Phase 7 counter** — `[0/4]` → `[0/8]`.
- **7.2** — a note that three artifacts live on a surface none of its five
  scans reaches, and that 7.6 owns it.
- **23-I3 (new open question)** — was the nx password reused elsewhere?

`kiss` audit note: a draft folded the distro-key clean into a fleet-wide
rollout of its own, which is Phase 5's job re-spelled. Two fan-out paths
that can disagree is worse than one, so the fleet-wide work stays with
Phase 5 and Phase 3 keeps only the pilot-box items.

Redaction note: this file and the plan deliberately do **not** reproduce the
password literal. It is already in four logs `git grep` cannot reach; a
fifth copy where it *can* reach is strictly worse — the same inversion the
redactor exists to prevent. (Caught in review: an early draft pasted the
literal three times, violating the `:must_not:` in its own body.)

## Evidence
- `cluster-instkey` registered as `nx` at Highest, outside the `fleet-*` glob. [`devbox_custimzation/C03/tk1789189903.md:13`]
- The same task re-registered by a second group. [`devbox_custimzation/C03/t21789190025.md:13`]
- Distro-side key append, not the Windows store. [`devbox_custimzation/C03/ik1789189637.md:13`]
- `fleetkey.pub` written with an inline `ssh-rsa` blob. [`devbox_custimzation/C03/st1789189850.md:13`]
- `k.txt` likewise, then catted into `authorized_keys`. [`devbox_custimzation/C03/kk1789189804.md:13`]
- Plan knows the two key stores differ, but only as a do-not-delete warning. [`.github/REPL/23.remove.relay.org.txt:320`]
- 3.4 grades the schedule census with a `fleet-*` glob. [`.github/REPL/23.remove.relay.org.txt:951`]
- `stage1b` seen only in a read-only wildcard probe. [`devbox_custimzation/C03/chk1789167651.md:13`]
- The relay leak the plan DOES cover, for contrast. [`devbox_custimzation/C02/c02tun.md:13`]
- Cleartext nx password echoed into a retained log at runtime. [`devbox_custimzation/C01/pwecho.md:13`]
- Four files carry it; all four footer "no key material". [`C01/{pwecho,mkuser,mkuser2,nxadmin}.md`]
- Redactor fires only after a keyword, so a bare assignment passes. [`bin/customization-dump.sh:105`]
- One stale queued group blocks re-provisioning on C06. [`devbox_custimzation/C06/base1789893203.md`]
- Mutating verbs land on C01/C02/C03 only; 16 ICMP rules are another team's. [`rg -o --no-filename` census, 162 groups]
