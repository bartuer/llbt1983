# Dev Box customization groups: `runAs: Admin` is LOCAL SYSTEM, and a green task can be a lie

**Measured 2026-09-07 on C01** (project ODSP), driving
`az devcenter dev customization-group` from the Windows host.

## The headline

```
task  __INTRINSIC_PowerShell__  runAs=Admin   ->  status: Succeeded
log:  "Running WSL as local system is not supported."
      "Error code: Wsl/WSL_E_LOCAL_SYSTEM_NOT_SUPPORTED"
```

**The task succeeded. The command inside it failed.** The customization
group reports whether the task *ran*, not whether it *worked*. Anything
that trusts the group status ships a green that is not true.

> **Rule: every bootstrap step must assert its own postcondition** —
> feature `Enabled`, distro listed, port 22 answering. Never the group
> status alone.

## `runAs: Admin` means LOCAL SYSTEM

Not "an administrator account". WSL refuses to run as LOCAL SYSTEM by
design, so the obvious bootstrap — `wsl --install` under `runAs: Admin`
— cannot work through customization groups at all.

That forces a two-phase shape:

| phase | context | work |
|---|---|---|
| **A** | `runAs: Admin` (LOCAL SYSTEM is fine) | enable `Microsoft-Windows-Subsystem-Linux` + `VirtualMachinePlatform`, install the WSL kernel, write `.wslconfig` |
| **B** | `runAs: User` (or first logon) | `wsl --install -d <distro>`, distro first-run, sshd enable, public-key drop |

Corroboration from a second source: Microsoft's own Dev Box
`imagedefinition.yaml` sample puts `wsl --install -d` under **`userTasks`**,
not `tasks`. Two independent routes, same split — **WSL distro work is
user-context work.**

## Getting the log at all — three non-obvious steps

The log is the only place the truth lives, and reaching it is fiddly:

1. `customization-group show` returns a per-task **`logUri`**.
2. Fetching it requires **`?api-version=2025-02-01`**, or the service
   answers `UnsupportedApiVersion` — the `logUri` it hands you is not
   directly fetchable.
3. It needs a **dataplane** token
   (`az account get-access-token --resource https://devcenter.azure.com`),
   *not* the ARM token used for Resource Graph.

```bash
T=$(az account get-access-token --resource https://devcenter.azure.com \
      --query accessToken -o tsv)
curl -s -H "Authorization: Bearer $T" "$logUri?api-version=2025-02-01"
```

:trap: `file` reports the body as `data` and `grep` calls it "binary",
which reads like a broken download. It is **UTF-8**, but PowerShell
output arrives space-expanded — `R u n n i n g   W S L` — so
**grep for a single token, never a phrase**, and do not waste time on
`iconv -f UTF-16LE` (it silently yields nothing).

## Argv traps in the CLI itself

- **`--tasks` wants a bare list** `[{...}]`, **not** the REST body's
  `{"tasks":[...]}`. Passing the REST shape fails with
  `Expect <class 'list'>, got {...}` and a Python traceback that looks
  like a CLI bug. The REST API and the CLI take *different shapes for
  the same field*.
- Build the `.cmd` with `{ echo; echo; } | sed 's/$/\r/'`, not
  `printf` — `printf` eats `\U` in `C:\Users\...` and yields
  `C:\Usersazhoutask.json`.
- Have the `.cmd` `cd C:\` first so a **relative** `@btask.json`
  resolves; an absolute Windows path through bash → ssh → cmd.exe is
  where the escaping bites.

## What does work

Confirmed on C01, no sshd and no prior contact with the box:

```
customization-group create --tasks @file  ->  NotStarted
customization-group show                  ->  Succeeded (1.4 s)
```

Arbitrary PowerShell, as LOCAL SYSTEM, on an unprovisioned Dev Box —
and `customization-task list` shows the three `__INTRINSIC__` tasks
(`PowerShell`, `Winget`, `GitClone`) are available with **no catalog to
author or attach**.

---

## `runAs: User` does not run unattended — it waits forever

Measured on C01 with a trivial `Write-Output 'HELLO'`:

```
group status : Running
task status  : WaitingForUserSession
```

It does not fail and does not time out. It **waits, indefinitely, for a
human to log into the box** — that is the literal state name the service
reports.

So neither arm works unattended:

| | context | outcome |
|---|---|---|
| `runAs: Admin` | LOCAL SYSTEM | runs now — but WSL refuses LOCAL SYSTEM |
| `runAs: User` | correct user | blocks on a login a fleet never provides |

### `--no-launch` does not rescue it

```
wsl --install --no-launch -d Ubuntu-22.04     (as SYSTEM)
-> Wsl/InstallDistro/WSL_E_LOCAL_SYSTEM_NOT_SUPPORTED
```

The refusal is in the **install** path, not only in first-run.

### …and it "exited with code 0"

The log records `Command exited with code 0` on that failure, which is
why the task reported `Succeeded`. **Neither the task status nor the
process exit code tells you the command worked.** Only the log does.

## A stuck group poisons the queue behind it

Customization groups run **serially per box**. Four stuck `userctx*`
groups left every later submission at `NotStarted`:

```
userctx1..4  Running      <- blocked on a login that never comes
nolaunch2    NotStarted
```

One careless `runAs: User` submission takes the **box** out of service
for automation, not just that task. At fleet scale that is 31 boxes one
bad payload away from silently stalling.

**Mitigations:**
- `fleet.py run` now treats `WaitingForUserSession` as terminal-for-us
  and returns **exit 3** with the reason, instead of awaiting forever.
- Before submitting, check the queue with `customization-group list`; a
  non-terminal group older than the current run is the signal.

## Remaining ways to install a distro unattended

- **`wsl --import <name> <dir> <tar>` as SYSTEM** — sidesteps Store
  provisioning and per-user first-run. Untested here; this is the next
  thing to try.
- **Bake WSL + distro into the pool image** — makes the bootstrap a
  no-op. Costs one image build.
- **One interactive logon per box** — last resort, and exactly the
  ritual the fleet plan exists to abolish.

---

## What LOCAL SYSTEM *can* do: the measured WSL boundary

All four probed on C01 with one discriminator — **a real error means the
call was allowed; a `WSL_E_LOCAL_SYSTEM_NOT_SUPPORTED` means it was
refused for the context.**

| command (as `runAs: Admin` = LOCAL SYSTEM) | result | verdict |
|---|---|---|
| `wsl --install -d Ubuntu-22.04` | `WSL_E_LOCAL_SYSTEM_NOT_SUPPORTED` | blocked |
| `wsl --install --no-launch -d …` | `Wsl/InstallDistro/WSL_E_LOCAL_SYSTEM_NOT_SUPPORTED` | blocked |
| `wsl -d X -u root -- echo hi` | `Running WSL as local system is not supported.` | blocked |
| **`wsl --import A B C.tar`** | **`The system cannot find the file specified.`** | **ALLOWED** |

So **SYSTEM can register a distro but cannot run anything inside it.**

### The consequence for provisioning

There is no post-import configuration step at this privilege level, so
the rootfs tar must arrive **already configured**:

- `sshd` installed and enabled
- `authorized_keys` in place
- the service set to start on boot

That collapses two of the earlier options into one: build a **prepared
rootfs tar** once, then choose only how to *distribute* it — `wsl
--import` per box, or baked into the pool image. Same artifact either
way.

**Prior art:** `251/start.ps1` ships exactly this shape — a prepared
tarball carrying sshd and `authorized_keys` — because a container cannot
be configured after the fact either. Two independent estates, same
constraint, same answer.

## Operational: a stuck group cannot be cleared

- `az devcenter dev customization-group` has **create / list / show
  only** — no cancel, no delete.
- REST `DELETE .../customizationGroups/<name>` → **HTTP 405**.

Mitigation is therefore **entirely preventive**. `fleet.py run` now
refuses `runAs=User` at submit time (exit 2) behind an explicit
`PRG_FLEET_ALLOW_USER=1` hatch.

**The queue is per-box and shared across teams.** C01 was observed
holding another team's `networkinventoryv3-20260907` alongside four of
mine — so a careless submission blocks *their* automation too. The only
candidate recovery is a box restart, which is **unverified** and should
not be done unilaterally on a shared box.

:trap: log fetches intermittently return `0 bytes` / `HTTP 401`. Both
times here the cause was **local**: the `.cmd` token helper had been
deleted by an earlier cleanup, so the token came back empty
(`tok_len=0`). Check the token length before concluding the log is
missing or auth has expired.

---

## `Test-NetConnection` lies on this host — always run the negative control

Probing whether a Dev Box is reachable on TCP/22 from the Windows side:

```
Test-NetConnection 10.30.2.154 -Port 22  ->  TcpTestSucceeded = True
Test-NetConnection 10.26.13.221 -Port 22 ->  True     (other region!)
```

That looked like proof that TCP/22 crosses all three region gateways.
It is not. The controls:

```
10.30.2.154 : 9999   ->  True
10.30.2.154 : 12345  ->  True
10.99.99.99 : 22     ->  True      <- this address does not exist
```

**Everything answers True.** Something on the path (proxy / NRPT / a
filtering middlebox) completes the TCP handshake regardless of target,
so the probe measures the middlebox, not the fleet.

Confirmed independently with a raw socket: `TcpClient.Connect()`
succeeds, then `Read()` fails with no data. A real `sshd` emits
`SSH-2.0-…` within milliseconds; **an empty stream after a successful
connect means nothing is listening.**

### Rules this earns

- **A reachability probe that has never been shown to return `False` is
  not a probe.** Run a known-bad host/port first, every time.
- **The only honest reachability test is a real protocol handshake** —
  an actual `ssh` connection, or at minimum reading the banner.
- Same shape as the `refused` vs `no route to host` rule: **the
  contrast is the evidence, never the single positive.**

:trap: `PING=False` alongside `TCP22=True` looks like the classic
"ICMP dropped, port open" pattern, which makes the false positive read
as a textbook result. It was not — the ping was the only *honest* half
of that output.

### What is still true

The WSL/Windows split is real and independently verified:

```
WSL:  ip route get 10.30.2.154  ->  via 172.25.144.1 dev eth0
                                    (WSL's own NAT)
```

The WSL stack has **no path to the corporate 10.x space at all**, so any
jump-host design must use the Windows side, not the WSL interface.
