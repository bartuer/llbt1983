# Stage 1 on a bare box is deadlocked between two rules we wrote

Found 2026-09-11 attempting to push the base layer (Windows ssh + WSL
sshd) to C04. Everything else for stage 1 is ready — the script exists
and is proven, the queue is clean, the port is allocated. The blocker is
a **conflict between two of this plan's own safety rules**, and it is
worth stating plainly rather than improvising past.

## The deadlock

A new box needs an outbound tunnel to sv before ssh works. Two routes,
and each is closed by a different rule:

| route | how | blocked by |
|---|---|---|
| **A** box generates its own keypair; only the **public** half travels | CI04 precedent (item 3.10) | needs one line in sv's `authorized_keys` — **3.10**: we have no admin path to sv |
| **B** reuse the **shared** `relay2` key already accepted by sv | proved: a new reverse forward on 2399 was accepted with no sv change | the **private** key must reach a bare box, and the only channel there is REST, which **retains the payload server-side** — **3.9** |

Route B's transport problem is not hypothetical. It is exactly how the
original exposure happened, recorded in 3.9:

```
Staging C02's relay key via `fleet run` printed the ENTIRE PEM
into the customization log:
  $raw='-----BEGIN RSA PRIVATE KEY-----|<REDACTED 2026-09-12: the real
  key bytes were quoted here.  Only ~40 of ~1700 chars, so not usable --
  but it matched the live nx.rsa prefix, so it was real material and had
  no business in a committed file.  The POINT of the quote is the SHAPE:
  a private key was echoed verbatim into a retained service-side log.>
```

So provisioning C04 the way C02 was provisioned would **re-commit the
exact mistake 3.9 exists to prevent**.

## What is NOT the blocker (measured, so it is not re-litigated)

- **Not sv refusing new boxes.** `relay2` is shared; a brand-new reverse
  forward on an unused port was accepted with no `authorized_keys`
  change (`ssh -W 127.0.0.1:2399 sv` → `SSH-2.0-OpenSSH_9.8`).
- **Not the REST channel being dead.** Against the *real* endpoint,
  `customization-group list` on C04 returns rc=0 and real history. The
  earlier silence was an invented hostname plus poisoned queues — see
  `rest-run-silent-failure-and-poisoned-queues.md`.
- **Not the script.** `provision.ps1 -DoWsl` took C02 from bare to
  Windows-ssh + WSL-ssh in one pass, idempotent, reboot-proof.
- **Not the port.** C04's relay port is 2303 (next free above the
  deployed 2301/2302/2323).
- **Not the human's WSL.** The *fleet* distro (`nx`, :2222) is created
  unattended by `-DoWsl`; only the *human* distro (`bazhou`, :2223)
  needs a logged-in session (9.12's S4U wall). Stage 1 does not need it.

## The three ways out, cheapest first

1. **One line on sv** — unblocks Route A permanently and is the clean
   shape (no secret ever crosses a log). Needs console/portal access to
   `47.77.236.244`, which item 3.10 already asks for. **This is the real
   ask**, and it is one line, not a rebuild.
2. **A second, write-capable admin key on sv** — 3.10's own remedy list.
   Same access requirement; strictly more capability than (1).
3. **Accept Route B with a rotation** — push the shared key via REST,
   *knowing* it lands in a retained log, then rotate it immediately
   afterwards. This trades a known exposure window for progress. It is
   the only option available without sv access, and it should be a
   deliberate, recorded decision — not something an autopilot does
   quietly.

I did **not** take (3) unilaterally. It knowingly writes a private key
into a service-side log that the repo's own rules forbid, and the
exposure is fleet-wide (`relay2` is shared by every box), so the blast
radius of getting it wrong is every box at once — not one.

## Rule

**When two safety rules collide, the collision is the finding.** The
failure mode here would be to satisfy whichever rule is more visible and
silently violate the other — leak a key to make progress, or declare the
box unreachable and stop. Naming the deadlock turns an invisible tradeoff
into a one-line ask with a known cost.

## RESOLVED 2026-09-11 — it was never only an access problem

The analysis above concluded the deadlock needed a human act (one line on
sv). That was **half right**. Two *code* defects were doing most of the
blocking, and both were invisible because they produced no output.

### Defect 1 — the script's interface forced a key leak

`provision.ps1` took the relay **private key** as `$PrivKeyB64`. The only
channel to a bare box is the REST task, which echoes its command verbatim
into a retained, token-readable log. So automating the script *required*
leaking a fleet-wide key — the exact mistake item 3.9 exists to prevent.

Obeying our own rule meant the script could not be driven at all. That is
why 29 boxes stayed bare while both working boxes were hand-built.

**Fixed by changing the interface, not by working around the rule**: the box
now runs `ssh-keygen -t ed25519` itself and emits only the **public** half as
`PUBKEY=`. No secret crosses REST. This is Route A — and it needed a code
change, not an access request.

`PUBKEY` is emitted on *every* run, not just the generating one: an
idempotent re-run must still tell you what to authorise.

### Defect 2 — two stacked silences broke `fleet run` for bare boxes

C04 was the first box to exercise this path since C02. A trivial
`Write-Output 'HI'` hung **>280 s with zero bytes on both streams**, and the
box's group list showed nothing had been submitted.

| # | silence | effect |
|---|---|---|
| 1 | `cp` of the tasks JSON to `/mnt/c/<file>` — **C:\ root is not writable** under the unelevated split token — error discarded | the file never existed |
| 2 | the create `.cmd` ran `>/dev/null 2>&1` | az's *"JSON file does not exist"* was thrown away |

The poll loop then waited forever for a group that was never accepted.

Fixed by staging the JSON in the **Windows user profile** (writable, and
where every other `.cmd` here already lives) and by **capturing** the
create's output, asserting it names the group before polling.

Measured, same command on C04:

```
before   rc=124 after 280 s · no output · nothing submitted
after    rc=5   in 13 s     · names the real error
fixed    rc=0   in 48 s     · "HI_FROM_C04" returned
```

### Status

`fleet provision --boxes C04 --stage base` now submits and runs for real —
group `base1789126879`, `-TunnelPort 2303 -DoWsl`. **Not yet proven to
completion**: the group was still `Running` ~25 min in (a WSL distro install
is genuinely slow), and the box's new public key still needs one line on sv
before the tunnel can dial out.

So the honest position: the **code** blockers are removed and the channel is
proven; the **one-line human ask (3.10) remains**. Do not report stage 1 as
done until `ssh C04wsl` answers.

### Rule

**A blocker attributed to access deserves one more look for a defect behind
it.** Here the access story was true *and* it was masking two bugs that would
have blocked the very next step anyway. "We are waiting on a human" is a
comfortable diagnosis — verify that it is the *only* one.

## FIRST AUTOMATED STAGE-1 RUN ON A BARE BOX — C04, 2026-09-11

`fleet provision --boxes C04 --stage base` executed end to end. Emitted
markers, in order:

```
CAP=Installed                       OpenSSH Server capability
SVC=Running                         Windows sshd
USER=nx,enabled=True,admin=True     the fleet account
KEY=skipped-no-pubkey               (no -PubKey passed; expected)
FW=ok                               firewall rule
VSCODE_ELEVATE=ok
PUBKEY=ssh-ed25519 AAAAC3Nza... fleet-CPC-bazho-0U0P5
TUNNEL_EXITED_EARLY=True
TUNNEL=started,sshprocs=0
DISTRO=absent
WSLCONFIG=mirrored
HVRULE=True
```

### What this PROVES

**Route A works.** The box generated its own ed25519 keypair and published
only the public half. No private key touched the REST log — the security
defect that made this script undriveable is genuinely fixed, verified on a
real box rather than by inspection.

Six stages are green: capability, sshd, the `nx` account, firewall, VS Code
elevation, and the mirrored-networking config.

### The two failures, and why NEITHER is a surprise

**`TUNNEL_EXITED_EARLY=True` / `sshprocs=0`** — the box dialled sv with its
brand-new key and sv rejected it, because that key is not in sv's
`authorized_keys`. This is item 3.10, exactly as predicted, and it is now
demonstrated rather than argued: the `PUBKEY=` line above is the literal
text that needs appending. `ExitOnForwardFailure=yes` is why it failed
loudly instead of hanging — the script is behaving correctly.

**`DISTRO=absent`** — `wsl --install` under LOCAL SYSTEM, which is the wall
`provision.ps1`'s own header documents
(`WSL_E_LOCAL_SYSTEM_NOT_SUPPORTED`, re-tested 2026-09-08 with a real
560 MB tarball). A customization group *is* LOCAL SYSTEM, so step 6 can
never succeed through REST. It is not a regression; it is the R-BOOTSTRAP
ordering: REST installs the Windows ssh layer, and the distro must be
created over **ssh**, once the tunnel is up.

### So stage 1 is TWO sub-stages, not one

```
1a  REST  -> Windows sshd + nx + PUBKEY        [WORKS unattended]
    ---- human: one line on sv authorized_keys ----
1b  ssh   -> WSL distro + sshd on 2222         [blocked on 1a's key]
```

The plan's "stage 1 ends when `ssh <box>wsl` answers" spans both. Anyone
reading `DISTRO=absent` as a script bug will waste time; the ordering is
forced by the platform.

### The one ask, now concrete

Append this to `root@47.77.236.244:~/.ssh/authorized_keys`:

```
ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIKt2sEViYXjmzkserwdODll+PbrGalaiCelUjxlni/Er fleet-CPC-bazho-0U0P5
```

Then re-run the same command: 1a is idempotent, the tunnel will establish,
and 1b becomes reachable over ssh.

## Port 22 is NOT reachable box-to-box — 2222 is. Measured 2026-09-11

Testing whether a same-subnet peer can reach a freshly provisioned box
directly (no relay), from C02:

| target | port | result |
|---|---|---|
| C03 `10.30.5.71` | 22 | closed |
| **C01 `10.30.2.154`** | **22** | **closed** |
| C01 `10.30.2.154` | 2222 | **OPEN** |

**C01 is the control, and it is what makes this conclusive.** C01 is a
fully working box — reachable, provisioned, in daily use — and its port 22
is closed to a peer exactly like C03's. So the block is not a defect in
C03's provisioning.

On C03 itself every local precondition is green (one combined probe):

```
Get-Service sshd                     -> Running
Get-NetTCPConnection -LocalPort 22   -> :: , 0.0.0.0   (listening on all)
Get-NetFirewallRule sshd-fleet       -> True
```

sshd is up, bound to `0.0.0.0`, and the Windows firewall permits it. The
traffic is dropped **between** the boxes — an Azure NSG / platform rule on
the Dev Box subnet, not anything `provision.ps1` controls.

### What this means for the "skip the relay" idea

Reusing the fleet key (`-PubKey`) is still correct and now installs
(`KEY=installed`), but it does **not** by itself give peer-to-peer reach on
port 22, because 22 never arrives. What *does* work peer-to-peer is
**2222 — the WSL sshd**, which is open between boxes today.

So the direct-mesh path exists, and it runs through the **WSL layer**, not
the Windows layer:

```
peer --2222--> WSL distro      WORKS (measured, C01)
peer ----22--> Windows sshd    BLOCKED (measured, C01 and C03 alike)
```

Which puts the chicken-and-egg back: 2222 only exists after the distro is
installed, and the distro is installed over ssh (`wsl --install` refuses
LOCAL SYSTEM, so REST cannot do it). For a box with no distro yet, the
reverse tunnel to sv remains the only inbound path — i.e. **the one line on
sv is still required for the FIRST box in a subnet**, but once one box has a
distro, it can seed its peers over 2222 without the relay.

### Rule

**A negative result needs a positive control in the same command.** "C03's
port 22 is closed" read as a C03 bug for two probes; "C01's port 22 is also
closed" turned it into a platform fact in one. Always probe a known-good
target alongside the suspect.

## CORRECTION 2026-09-11 — `wsl` is blocked for LOCAL SYSTEM, NOT for ssh

I wrote that stage 1b "is blocked on 1a's key" and that the sv line gates the
distro. **That scopes the constraint too widely.**

What is actually measured in `provision.ps1`'s header is that *a
customization group* — i.e. LOCAL SYSTEM — cannot run any `wsl` verb
(`WSL_E_LOCAL_SYSTEM_NOT_SUPPORTED`, including `--import` with a real 560 MB
tarball). It says nothing about ssh.

Verified on a working box, as `nx` over ssh:

```
ssh C02win 'whoami'    -> cpc-bazho-pmbmn\nx
ssh C02win 'wsl -l -q' -> Ubuntu
```

**`wsl` works fine over ssh.** So the distro step is not gated by the key at
all — it is gated only by *having any shell on the box that is not SYSTEM*.

### Why that distinction matters

It reframes what the sv line is for. The tunnel is needed **to reach the box
from here**, not to make `wsl` legal. Two independent facts:

| need | blocked by |
|---|---|
| run `wsl` on the box | LOCAL SYSTEM — fixed by *any* non-SYSTEM shell |
| reach a bare box's Windows sshd from helix | no inbound path (port 22 closed peer-to-peer, no tunnel yet) |

C03 confirms the second half: `10.30.5.71:22` is closed from a same-subnet
peer, so today there is genuinely no way in except the relay.

### The route this opens — `--import`, staged by REST

`provision-human.ps1` already proves the pattern for the *human* distro:
stage a `.ps1` on disk, have it run in a user session, and `wsl --import` a
prepared rootfs rather than `wsl --install` a bare one. Two advantages:

- `--import` inherits the fleet distro's payload (docker, git-lfs with the
  smudge filter, an authenticated copilot CLI, `/workspace` on the big ext4
  disk) instead of a bare Ubuntu;
- REST **can** write files and register a scheduled task as SYSTEM even
  though it cannot run `wsl` — so the staging half needs no ssh.

So a bare box can be taken further than stage 1a without the relay:

```
REST (SYSTEM)  -> write  C:\Users\bazhou\<stage1b>.ps1   + a logon/startup task
task (non-SYSTEM) -> wsl --import <rootfs>  -> sshd on 2222
```

`provision.ps1` does **not** do this yet — it calls `wsl --install -d` inline
(which SYSTEM refuses) and stages nothing. That is the gap, and it is a
script change rather than an access request.

### Rule

**Scope a measured constraint to the context it was measured in.** "WSL
refuses LOCAL SYSTEM" became "WSL is blocked until the tunnel exists" in my
head, which quietly made a solvable problem look like a human gate.

### Staging implemented, and the half-result it produced

`provision.ps1` now detects `S-1-5-18` (LOCAL SYSTEM) and, instead of
calling `wsl` inline and reporting `DISTRO=absent`, writes a `stage1b-wsl.ps1`
and registers a task to run it as `$FleetUser`. Measured on C03:

```
DISTRO=STAGED:C:\Windows\Temp\stage1b-wsl.ps1
```

That is already better than `absent` — it names an artifact instead of a
silent failure. But the task has **not run**:

```
Get-ScheduledTask  -> State: Ready
LastTaskResult     -> 267011   (= "task has not yet run")
```

**Why:** the trigger is `AtStartup`, and a task registered with `-User nx`
only runs when that principal can be logged on. `nx` has never signed in on
C03, and the box has not rebooted since. `Start-ScheduledTask` returns
success but the task stays `Ready`.

Two further notes so the next reader is not misled:

- It staged to `C:\Windows\Temp`, not `C:\Users\nx` — the fallback fired
  because **the profile directory does not exist until the account first
  logs on**. Writing to `C:\Users\<user>` on a fresh box is not safe to
  assume.
- The `WSL_E_LOCAL_SYSTEM_NOT_SUPPORTED` in that same log is the **probe**
  (`wsl -l -q`, which I ran through REST, i.e. as SYSTEM) — *not* the task.
  Reading it as the task failing would be wrong; the task never started.

So the staging mechanism is correct and the trigger is not. The options are
a logon trigger that fires when `nx` first signs in, running the task as
SYSTEM-with-a-different-mechanism (which does not help — SYSTEM is the
problem), or simply doing it over ssh once the tunnel exists, where `wsl`
provably works (`ssh C02win 'wsl -l -q'` -> `Ubuntu`).

**The honest status: this removes a silent failure and names the remaining
gap; it does not yet create a distro on a bare box.**
