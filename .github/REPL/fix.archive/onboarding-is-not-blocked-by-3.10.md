# Onboarding 28 more boxes is NOT blocked by the relay lockout

Measured 2026-09-11, prompted by the user asking for two-layer ssh
(Windows `nx` + WSL user) on **all** dev boxes. Items 3.7, 3.8 and 9.18
all record that this is blocked on item 3.10 ("we can no longer add a
box to the relay"). **That is wrong**, and the error has been costing
the rollout.

## What 3.10 actually blocks

3.10 is true as far as it goes: `relay2` is restricted
(`restrict,port-forwarding,command="/bin/false"`), so it cannot edit
sv's `authorized_keys`, and we have no admin path to sv.

The inference drawn from it — *"therefore a new box cannot join"* —
assumed each box needs **its own key** appended to sv. It does not.

## The measurement that overturns it

`relay2` is a **shared** credential, and the boxes already hold it
locally:

```
C01win  %ProgramData%\ssh\fleet  ->  relay.key, relay2.key
        fleet-tunnel task        ->  Running
```

So a box does not authenticate *as itself*; it dials out with the same
key every other box uses. The decisive test — open a **brand-new**
reverse forward on a port nothing was using:

```
ssh -i ~/.ssh/relay2 -N -R 2399:127.0.0.1:22 sv
ssh -i ~/.ssh/relay2 -W 127.0.0.1:2399 sv   ->  SSH-2.0-OpenSSH_9.8
```

sv accepted the new forward and routed it back. **No change to
`authorized_keys` was required.**

## Therefore

| claim | verdict |
|---|---|
| 3.10 blocks adding a new **key** to sv | **true** |
| 3.10 blocks onboarding a new **box** | **false** |

The 28 unprovisioned boxes are unreachable because **nothing has
provisioned them yet** — not because the relay refuses them. Confirmed
from the other direction: a sweep of all 254 addresses on
`10.30.2.0/24` finds sshd on exactly two hosts (C01, C02), and only
three relay ports answer (2301 → C01, 2302 → C02, 2323 → helix).

## What onboarding actually needs, per box

Nothing here requires sv's cooperation:

1. `provision.ps1` over the **REST** channel (the only channel that
   reaches a box with no sshd — R-BOOTSTRAP), which installs Windows
   sshd + the `nx` account;
2. the shared `relay2.key` staged to `%ProgramData%\ssh\fleet`;
3. a `fleet-tunnel` scheduled task dialling sv on **a free port**;
4. `provision-wsl.sh` for the distro on 2222.

Port allocation is the one real constraint, and item 3.13 already fixed
its trap: the naive `PORT_BASE + index` walk lands on **2323**, which is
helix's live tunnel, and would have pointed a box at helix's own sshd —
a wrong box answering correctly.

## Why this matters beyond the rollout

The plan recorded a *derived* blocker ("so a new box cannot join") next
to a *measured* one ("relay2 cannot edit authorized_keys"), and the
derived one was never re-tested. Three items then inherited it.

**Re-measure a blocker before planning around it.** This is the third
time in this plan an expired blocker was found still standing: 9.3's
"office-org consent" (the repo shipped as an artifact instead), 9.21's
"CLI not installed" (it was, on another drive), and now this one.
