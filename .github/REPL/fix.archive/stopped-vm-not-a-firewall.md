# The stopped VM that looked like a firewall

**2026-09-16.** One session spent chasing a network-policy problem that was
a process-lifecycle problem. Recorded so the next reader does not repeat it.

## Symptom

```
$ ssh -vvv c04wsl
debug1: Executing proxy command: exec ssh -q -W 127.0.0.1:2200 c04win
debug1: Local version string SSH-2.0-OpenSSH_9.0
kex_exchange_identification: Connection closed by remote host
Connection closed by UNKNOWN port 65535
```

`c04win` worked. `c04wsl` did not. Four of five boxes.

`kex_exchange_identification: Connection closed` **reads like sshd rejecting
you.** It is not. It is the `ProxyCommand` hop landing on a host port with
no listener behind it.

## Root cause

**The WSL VM was not running.** `vmwp` absent on the host. Nothing was
listening on `127.0.0.1:2200` because there was no VM to listen.

Everything that *looked* like the cause was already correct:

| checked | value | verdict |
|---|---|---|
| `networkingMode` (running, `wslinfo`) | `mirrored` on c02–c05 | correct |
| sshd inside distro | `active` / `enabled` | correct |
| distro address | real `10.30.x` | correct |
| `vmIdleTimeout` | `-1` | correct |
| `wsl-keepalive.service` | `active/enabled` | correct |
| Hyper-V `DefaultInboundAction` | `Block` | **red herring** |

## The three settings that sound identical and are not

This is the whole lesson:

```
vmIdleTimeout=-1       -> do not REAP a running VM    (does NOT start one)
wsl-keepalive.service  -> keep systemd busy INSIDE    (does NOT start one)
fleet-wsl-boot task    -> START the VM                <-- THIS WAS MISSING
```

An in-distro keepalive cannot start a VM that is already stopped — it is on
the filesystem that is not running. `vmIdleTimeout` governs reaping, not
launching. Both were present and the fleet was still dark.

## Fix

`bin/provision.ps1` §6c registers `fleet-wsl-boot`: a `schtasks /XML` task
with an `InteractiveToken` principal naming the distro owner's SID, whose
action is

```
wsl.exe -d Ubuntu -u root --exec /bin/sh -c "systemctl start ssh; exec sleep infinity"
```

Graded by `RULE-8` in `bin/rules-audit.sh` (mutation-tested both ways).

### :trap: `/End` before `/Run`

The action is `sleep infinity`, so the task sits in `Status=Running`
**forever, by design**. With `MultipleInstancesPolicy=IgnoreNew` a later
`/Run` is **silently discarded** — `schtasks` still prints
`SUCCESS: Attempted to run the scheduled task`, and nothing happens.

Measured on c05: `VMWP=0` while the task reported `Running`. A dead VM
behind a task that claims to be running is the worst kind of false green.
`/End` first, then `/Run`.

## Falsification test (this is what makes it a result)

```
kill vmwp on c05        -> VMWP_NOW=0
ssh c05wsl              -> Connection timed out during banner exchange   (reproduced)
schtasks /End + /Run    -> VMWP=1
ssh c05wsl              -> RECOVERED CPC-bazho-ZLP0K 10.30.5.74
```

Outcome: **`cNNwsl` went from 1/5 to 5/5.**

## What was NOT the cause — retractions

- **Hyper-V firewall.** `DefaultInboundAction=Block` is real, and
  `Set-NetFirewallHyperVVMSetting -DefaultInboundAction Allow` **does not
  stick** (policy-enforced; reads back `Block`). It was still not the cause.
- **`firewall=false` in `.wslconfig`.** Tested on c04 with a genuine VM
  restart: cross-box stayed `TIMEOUT`, same-box went green only once the VM
  was awake. **Reverted** — do not leave it behind as a cargo-cult setting.
- **`networkingMode` drift.** Real, but **c01 only** (config written 19h
  after boot, so it still runs `nat` with a `wslrelay` on host `:2200`).
  c01 is the box the session is driven from; I wrongly generalised its
  state to the fleet. c02–c05 were `mirrored` all along.

## The relay MUST use 127.0.0.1, NOT the 10.30 address

Natural question once the distro has a real `10.30.x` address: shouldn't
`cNNwin -> cNNwsl` now hop via that address instead of loopback?

**No. Measured on c05, and it is the opposite of the intuition:**

```
from the c05 HOST:
  HOST_127.0.0.1_2200      = CONNECTED
  HOST_10.30.5.74_2200     = NO
  CONTROL_10.99.99.99_2200 = CONNECTED    <-- the liar, ignore
```

Confirmed with real ssh (the only evidence that counts):

```
ProxyCommand ssh -W 127.0.0.1:2200  c05win  -> LOOPBACK_PATH_OK 10.30.5.74
ProxyCommand ssh -W 10.30.5.74:2200 c05win  -> Connection closed by UNKNOWN port 65535
```

The binding is NOT the explanation — sshd listens on the wildcard, and the
VM reaches that address fine from the inside:

```
inside the c05 distro:
  LISTEN       = 0.0.0.0:2200, [::]:2200     <-- wildcard, not loopback-only
  SELFIP       = 10.30.5.74
  VM_TO_OWN10  = CONNECTED                   <-- works from INSIDE
```

So `10.30.5.74:2200` is listening and reachable *within* the VM, yet `NO`
from the host one layer away. **That gap is the Hyper-V inbound filter,
not a bind address.**

**Why.** Under `mirrored`, the VM shares the host's network stack, and
`LoopbackEnabled=True` on the WSL vmcreator makes host<->VM loopback traffic
bypass Hyper-V filtering entirely. Traffic to the host's *own* `10.30.x`
address is not that path — it goes out through the filtered/fabric path,
which is the same path that blocks cross-box (see below).

So: **the existing `ProxyCommand ssh -q -W 127.0.0.1:2200 cNNwin` is
correct under mirrored and must not be "modernised" to the 10.30 address.**
The host-loopback hop is not a NAT leftover; it is the only unfiltered
host->VM route.

(c01 is the exception for a different reason: it still runs `nat`, so its
`:2200` loopback listener is a real `wslrelay` process rather than the
mirrored stack. Same alias, same result, different mechanism.)

## Still open: cross-box 10.30.x is a FABRIC block, not a box setting

From c03's **host**, to peer **hosts**, port **22** (Windows sshd — known
good via relay):

```
HOST_10.30.5.25_22   = NO
HOST_10.30.2.95_22   = NO
HOST_10.30.5.74_22   = NO
CONTROL_10.99.99.99_22 = CONNECTED   <-- the liar
```

Even c03 -> c04, same `10.30.5.x` subnet, fails. Windows-tier port 22 is
blocked host-to-host, so **no WSL-side or Hyper-V-side setting can fix it.**
Peer-to-peer mesh needs a fabric/NSG change. The relay is unaffected.

## :trap: the probe that lies

`Test-NetConnection` — and any bare TCP connect — **completes handshakes for
addresses that do not exist** on this network. `10.99.99.99:2200` returns
`CONNECTED`. First caught in `7a5b2e1`, lost, rediscovered twice in this
session.

**Always run the negative control. Only a real `ssh` is evidence.**
`Permission denied (publickey)` is a reachability SUCCESS.

## :trap: same-box proves nothing about cross-box

`LoopbackEnabled=True` on the WSL vmcreator means host<->VM traffic
**bypasses Hyper-V firewall rules entirely**. c03 reaching its own
`10.30.5.71:2200` never crossed the `Block` policy. That result was used to
retract the firewall theory; it could not support the claim either way.

## Recurrence, 2026-09-16 later the same day — 5/5, not 4/5

`box-ready.sh c01 c02` (user report: "cluster all down again from c01 2
c02") showed the identical `SSHD=DOWN` shape on BOTH boxes. Widening the
sweep to the whole fleet found it on all five: `c03`/`c04`/`c05` were
ALSO down, just not yet reported.

**This time `vmwp` was RUNNING on every box** (`Get-Process vmwp` -> a
real PID, all five) — a genuine change from the original symptom, where
the VM itself was stopped. So this was not a repeat of the same root
cause; it was the SAME externally-visible shape (`kex_exchange_identification:
Connection closed`, host-loopback `127.0.0.1:2200` refusing) produced by
a DIFFERENT failure one layer up: the `fleet-wsl-boot` task's own
`sleep infinity` action had exited (State=`Ready`, not `Running`;
`LastTaskResult=3221225786` = `STATUS_CONTROL_C_EXIT`) on every box, so
nothing was left holding `ssh` started inside the VM even though the VM
itself never went away.

:HOW_THIS_WAS_TOLD_APART_FROM_THE_ORIGINAL, without guessing — same
falsification discipline as the first pass, one rung up the stack:
    `Get-Process vmwp`                    -> PID present (all 5)
    `Get-ScheduledTask fleet-wsl-boot`     -> State=Ready (not Running)
    `(Get-ScheduledTaskInfo ...).LastTaskResult` -> 3221225786
A `Ready` state with a `CONTROL_C_EXIT` result code is the task's own
process having been killed, not "never ran" (that would read `267011`,
see the plan doc) and not "VM absent" (that would show no `vmwp` PID at
all, as in the original write-up above).

:FIX_IS_THE_SAME_VERB, applied at the CORRECT layer — `/End` then `/Run`
on `fleet-wsl-boot`, same as the original fix, because the missing piece
was identical (nothing had re-issued `systemctl start ssh` inside a VM
that was otherwise fine): all five boxes recovered, `box-ready.sh` and
`service-ready.sh` both green fleet-wide within two minutes of the fix.

:WHY_THIS_MATTERS_ENOUGH_TO_ADD_A_SECTION, not just re-run the fix
silently — the ORIGINAL doc's title and structure center on "the VM was
not running"; a reader who pattern-matches on that framing and stops at
`Get-Process vmwp` returning a PID will conclude "not this bug" and go
looking for a NEW cause, when the actual gap is one level up the same
stack and the same verb fixes it. Check the SCHEDULED TASK'S own result
code, not just whether its host VM process exists -- a task can be
`Ready` (i.e., its own supervised process already died) while the VM it
was supposed to be keeping busy is still perfectly alive.

:STILL_UNEXPLAINED — why all five boxes' boot-task processes exited at
roughly the same time is not established here; a coordinated event
(fleet-wide VM idle-reap boundary, a shared host-side maintenance
window, or simply this being the day all five were provisioned and each
task's underlying `sleep infinity` process happened to reach some common
lifetime limit) is plausible but not measured. Flagged rather than
speculated on further.
