# PARTLY WITHDRAWN 2026-09-25 — a logon session is NOT sufficient

> **Read the update at the bottom first.** The `quser` correlation below is
> real and reproducible. The *causal* reading of it — "give the box a
> session and the distro stays up" — was **tested and FAILED.**

# (original) A WSL distro dies without a Windows logon session — not from an idle timeout

**2026-09-24.** I reported "C06/C07 need `vmIdleTimeout=-1`" **three times**
in one session. It was already set. This is what the measurement actually
showed, and what the two obvious fixes cost.

## The claim, and the one command that refuted it

    C06  C:\Users\bazhou\.wslconfig
      [wsl2]
      networkingMode=mirrored
      vmIdleTimeout=-1

Byte-identical to C08, which stays up for days. So the fix I proposed three
times was a **no-op**, and a single `Get-Content` would have said so at any
point before I proposed it.

## The actual discriminator: `quser`

| box | `quser` | distro |
|---|---|---|
| m00 | `bazhou 2 Disc 1+06:01` (9/22) | stays up |
| m03 | `bazhou 2 Disc 5+22:10` (9/16) | stays up |
| m08 | `bazhou 2 Disc 1+06:01` (9/15) | stays up |
| m17 | `bazhou 2 Disc 9:13` (9/22) | stays up |
| C03 | `bazhou 2 Disc 5+16:00` (9/16) | stays up |
| C06 | **`No User exists for *`** | dies <60 s |
| C07 | **`No User exists for *`** | dies <60 s |

Perfect separation, 9/9 once C01/C02/C17 are included.

**Read `Disc` carefully — it means DISCONNECTED, not logged on.** Nobody is
sitting at these machines. Someone RDP'd in once, weeks ago in some cases,
and closed the window. The session *object* persists, and that is the whole
mechanism. This is why the finding is not "a human must be present".

## Why it kills the distro

WSL2 runs a per-user instance whose lifetime is held by reference to the
session that started it. `wsl.exe` invoked over WinRM runs in a **network
logon (type 3)**, which is destroyed the moment the call returns — and the
distro goes with it.

The measured signature is the giveaway, and it is one this repo had already
recorded in another context:

    vmwp = 1                      <- the VM worker process is ALIVE
    wsl -l -v -> Ubuntu Stopped   <- the distro is NOT

The VM survives; the user's instance does not. Anything that grades `vmwp`
reports a healthy box that nothing can reach.

## Two fixes that look right and do nothing

| fix | why it looks right | measured result |
|---|---|---|
| `vmIdleTimeout=-1` | it is *the* idle knob | **already set** |
| `wsl-keepalive` systemd unit | R-NORELAY names it as the sanctioned keepalive | **0/6 over 3 min** |

The keepalive is the instructive failure. It is the *correct* mechanism by
the rule book, it was `active` **and** `enabled`, and it changed nothing —
because it runs **inside** the distro. A process cannot hold open the thing
being destroyed around it. It prevents the VM going *idle*; it cannot
prevent the VM being *torn down from outside*.

I kept the unit installed anyway, because it is right for the post-logon
case — but keeping it is not evidence it worked, and the 0/6 is recorded so
nobody re-derives that.

## Status of the claim: well-supported, NOT proven

The correlation is 9/9 with perfect separation, and the mechanism predicted
**both** failed fixes in advance — which is the strongest thing going for
it. But it is still correlation. The causal test is one RDP login to C06,
a disconnect, and confirmation that the distro then persists, with C07 held
as an untouched control.

Given how often "my measurement disagrees with the obvious explanation"
turned out to favour the measurement today, the honest label is
**well-supported hypothesis**, not settled fact. Plan 29 Phase 1 gates
everything else on that test.

## What to do about it

One RDP login per box, then **disconnect rather than log off**. Seconds of
human time, once per box.

The automated alternatives are all closed, and re-trying them is waste:

- S4U scheduled tasks fail because the account is **Entra-only**
  (`bootstrap.checklist.md`);
- R-NORELAY bans `New-LocalUser` and `fleet-wsl-*` tasks outright;
- registry autologon works but requires a **stored credential on the box** —
  worse than the problem.

`wsl-wake.sh` remains useful, but only as documented: it buys reachability
**for the duration of the call**, not a box that stays up. C06/C07 were
woken four times in one session, each wake lasting under an hour.

## The meta-lesson

Three assertions, zero measurements, and the refuting command took one
second. The pattern that produced it: I had a *plausible mechanism*
(`vmIdleTimeout` is literally the idle setting) and never asked whether the
precondition held. **A fix worth proposing is a fix worth verifying is
needed** — check that the thing you are about to set is not already set.


---

# 2026-09-25: the falsifying test ran, and the hypothesis did not survive

Plan 29 Phase 1 asked for exactly one thing: a logon session on C06/C07,
then watch whether the distro persists. The user supplied it — both boxes
now show a **live** session, not even the `Disc` form the healthy boxes
carry:

    C06  bazhou rdp-sxs26073... 2 Active  9/25/2026 6:47 AM
    C07  bazhou rdp-sxs26073... 2 Active  9/25/2026 6:46 AM

Woken over WinRM, both reached `UP on 2200`. Then:

    t+00m00s  C06=dark  C07=UP
    t+00m30s  C06=dark  C07=dark
    t+01m00s  ... through t+04m30s, both dark

**A session was present and the distro still died inside a minute.** So
"no logon session" cannot be the cause, or at least cannot be the whole
cause. The prediction was explicit and it was wrong.

## What the 9/9 correlation actually was

Every healthy box has a session *and* stays up; C06/C07 had neither. That
is consistent with the causal story — and equally consistent with both
being **downstream of a third thing** these two boxes lack. A perfect
separation across 9 samples felt like strong evidence; it distinguished
nothing, because no sample had one property without the other. **The test
that mattered was the one that produced the missing cell**, and it took a
human with RDP to create it.

## Docker Desktop was checked and is NOT the difference

The next hypothesis offered was that C06/C07 had Docker Desktop
force-installed, and should be moved to WSL-native docker like the other
boxes. Measured before acting:

    C06   DD_EXE=True  DD_SVC=Stopped
    m08   DD_EXE=True  DD_SVC=Stopped   <- stays up for days
    m03   DD_EXE=True  DD_SVC=Stopped   <- stays up for days
    m00   DD_EXE=True  DD_SVC=Stopped   <- stays up for days

Installed and stopped **everywhere**, including on boxes with no problem.
`wsl -l -v` is also identical — a single `Ubuntu`, no `docker-desktop`
distro on either side. So uninstalling Docker Desktop on C06/C07 would
have changed a variable that is already constant across the fleet, and any
apparent improvement would have been coincidence.

(m13 *does* carry a stopped `docker-desktop` distro, which is why
`box-ready.sh` renders `NXWSL=EXTRA:2` there. m13 stays up. That is a
second, independent reason the extra distro is not the mechanism.)

## Standing state of the question

- **UNKNOWN.** Both leading hypotheses are now measured and dead:
  `vmIdleTimeout` (already set), `wsl-keepalive` (0/6), logon session
  (present, still dies), Docker Desktop (present fleet-wide).
- What is *still* true and still useful: `vmwp=1` alongside
  `Ubuntu Stopped` — the VM worker survives while the distro does not.
  Whatever kills it acts on the distro, not the VM.
- The SESSION column added to `box-ready.sh` remains worth keeping, but
  **its justification is now empirical, not causal**: it correlates with
  health. It must not be described as the fix.

## The lesson

I wrote "well-supported hypothesis, not settled fact" and then built a
gate, a plan and three commits on top of it. The honest version of that
caution would have been to hold the gate until the test ran. A hypothesis
that survives only because nobody has produced the discriminating case is
not supported — it is **untested**, and those are different words.


## 2026-09-25, later: the guest is powering ITSELF off, and WSL is asking it to

Hyper-V's own log names the actor:

    'CFF599D2-...' was shut down by the guest operating system.

Not killed from outside. And the distro's journal, from the boot BEFORE a
death, carries the request:

    WSL (2 - init-systemd(Ubuntu)) ERROR: InitTerminateInstanceInternal:2763:
    systemctl poweroff did not terminate the instance in 10000 ms,
    calling reboot(RB_POWER_OFF)

That is **WSL's idle-termination path**. So the shutdown is orderly and
initiated by WSL itself — which is precisely what `vmIdleTimeout=-1` is
supposed to disable.

### And the config IS correct — verify over WinRM, not over the distro

A first read of `/mnt/c/Users/*/.wslconfig` came back EMPTY and looked like
the smoking gun. It was an artifact: **the distro died mid-command**, so
the shell producing the output vanished. Re-read over WinRM, which outlives
the distro:

    C06  EXISTS=True LEN=53 BODY=[[wsl2] networkingMode=mirrored vmIdleTimeout=-1 ]
    C07  EXISTS=True LEN=51 BODY=[[wsl2] networkingMode=mirrored vmIdleTimeout=-1 ]

Exactly one `.wslconfig` on the box (`C:\Users\bazhou\.wslconfig`), same
content as the healthy boxes.

**Never diagnose a dying box with a probe that runs inside it.** The empty
read was a property of the corpse, not of the file — the same
probe-vs-world error this estate keeps producing, and it would have sent me
to "rewrite the config", which is already correct.

### Where that leaves the cause

`vmIdleTimeout=-1` is present and WSL is terminating for idle anyway. So
either the setting is not being honoured on these two boxes, or a second
mechanism drives the same code path. Both are testable and neither is
tested yet. **Still UNKNOWN — but the search has moved from "what is
missing" to "why is a present setting being ignored", which is a much
narrower question than this file started with.**
