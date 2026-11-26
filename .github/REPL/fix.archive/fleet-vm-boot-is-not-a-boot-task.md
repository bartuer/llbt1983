# `fleet-vm-boot`: a LOGON task — and the evidence does NOT say it is safe to remove

> **CORRECTED 2026-09-23, TWICE, BY THE USER.** The first version of
> this note concluded the task was redundant "because c00 does not need
> it". Both halves of that were wrong:
>
> 1. **A timezone artifact.** Windows reports `LastBootUpTime` in LOCAL
>    time; the distro's `uptime -s` is UTC — an 8 h offset on these
>    boxes. The original table compared the two directly and drew a
>    conclusion from the gap.
> 2. **c00 proves nothing about reboots.** Its distro was installed BY
>    HAND (plan 21 Phase 1), so it has never been through an unattended
>    reboot. "c00 works without the task" is evidence about a running
>    box, not about recovery.
>
> :USER_VERBATIM_2026-09-23: *"because 00 is manually setup, so we do
> not know if it can survive Windows reboot, let's keep it, when we can
> verify the wsl will survive Windows host reboot, fleet-vm-boot is
> unnecessary, otherwise, we need it"*
>
> **The task STAYS until a reboot is actually observed.** What follows
> is what is genuinely measured.

# What is measured

MEASURED 2026-09-23. The user asked: *"what is fleet-vm-boot for? is
that necessary? because 00 do not need that"*. The name IS wrong — it
fires at logon, not at boot. Whether it is NECESSARY is a separate
question, and the answer is **not yet known** (see the correction
above).

## What it claims to be

```
ACTION    wsl.exe -d Ubuntu -u root --exec /bin/sh -c "systemctl start ssh; exec sleep infinity"
TRIGGER   MSFT_TaskLogonTrigger
PRINCIPAL bazhou / Interactive
STATE     Running   RC=267009
```

Three jobs in one line: launch the WSL VM, start sshd inside it, and
hold it open (`sleep infinity` never exits, so WSL never reaps the VM).
`RC=267009` (`0x41301`) reads like an error and is the healthy state.

## What it actually is — a LOGON task, not a boot task

The trigger is `MSFT_TaskLogonTrigger` with `LogonType=Interactive`. It
fires when a human signs in. It does not fire at boot, and
`AutoAdminLogon` is empty on these boxes.

**Re-measured with BOTH clocks in UTC** (`$b.ToUniversalTime()` against
`uptime -s`), which is what the first attempt got wrong:

| box | Windows booted (UTC) | distro up since (UTC) | gap | has the task? |
|-----|----------------------|------------------------|-----|---------------|
| c00 | 2026-09-22 03:42 | 2026-09-22 10:44 | +7 h | **no** |
| c01 | 2026-09-10 06:19 | 2026-09-16 10:23 | +6 d | yes |
| c02 | 2026-09-10 18:59 | 2026-09-16 03:43 | +5 d | yes |

**What this actually shows: on NO box did the distro come up with the
Windows boot — with or without the task.** Every distro was started
hours or days later, by a logon or by hand.

So the table does not discriminate. It is consistent with "the task does
nothing at boot" AND with "nobody has rebooted these boxes and then
waited for an unattended recovery". **It cannot tell those apart**, and
the honest reading is that the experiment has not been run.

Last-run times: both fired `09/23 01:xx` — a recent *logon*, not either
machine's boot. That confirms the TRIGGER is logon; it says nothing
about whether the task is needed.

## What actually keeps the VM alive

Two layers, neither of which is a Windows task, and both present on
**all** boxes including c00:

```
.wslconfig      vmIdleTimeout=-1        WSL never reaps an idle VM
in-distro       wsl-keepalive.service   active/enabled -- a process exists
```

Measured on c00 / c01 / c02: `IDLE=vmIdleTimeout=-1`,
`DISTRO_KEEPALIVE=active/enabled`, `VMWP=1` on all three. c00 has both
and **no task at all**, and has been up 13 h.

## Is it redundant? UNKNOWN — and that is the finding

- **Keeping a running VM up** — done by `vmIdleTimeout=-1` +
  `wsl-keepalive`. The task adds a third `sleep infinity` on top.
- **Starting a stopped VM after reboot** — it does *not* do this,
  because it triggers on logon. Nothing on any box does this today.
- **Starting sshd** — `systemctl start ssh` also runs from
  `/etc/wsl.conf`'s `[boot] command=` and from the distro's own systemd
  once the VM is up.

c00 is **not** the control that settles it. It has no task and stays up
— but its distro was installed by hand and it has never been observed
recovering from an unattended reboot. It is evidence that the two layers
keep a RUNNING VM alive. It is not evidence about starting a stopped one.

## The one thing that is genuinely lost

After a Windows reboot **with nobody signed in**, no box comes back —
with or without the task. The task would fire at the next interactive
logon and start the VM then; without it, a human must run `wsl` (or
`box-bootstrap.sh`) themselves. That is a difference of *one command
after a logon that has to happen anyway*, not a difference between
recovering and not recovering.

> The honest summary: `fleet-vm-boot` fires at **logon**, so it is
> misnamed — but "misnamed" is not "unnecessary". Whether anything
> brings a distro back after an unattended reboot is **UNTESTED on every
> box in this fleet**, and until that test is run the task is the only
> candidate mechanism. **Keep it.**

## Why this matters beyond tidiness

`fleet-wsl-boot` (its old name) is the task the CDI investigation's
delete-glob named, and plan 23 renamed it rather than deleting it
*because it was believed to be the only thing that starts the VM*. The
rename was the right call regardless — it empties the named glob without
betting on an untested belief. Removing the task entirely would:

- empty the `fleet-*` task namespace on every box, matching c00 exactly
  (plan 23's G3 target becomes **zero tasks**, per ruling 23-D6);
- remove the last `Interactive`/`bazhou`-principal fleet artifact from
  the Windows tier;
- and **risk the fleet's only logon-time VM starter on an untested
  assumption.**

**The gate is one observation**, and it costs a reboot somebody is
already doing: reboot a box, do NOT sign in, and check from a peer
whether `:2200` answers. If it does, nothing needed the task and it can
go fleet-wide. If it does not, the task is load-bearing and the name is
the only thing wrong with it. c01 must be rebooted anyway to finish its
`UninstallPending` sshd removal — that reboot is the experiment.

:trap: **Do not remove it and a box's `.wslconfig` idle setting in the
same change.** The two layers are what make the task redundant; drop
both and an idle VM gets reaped with no supervisor at all. Verify
`vmIdleTimeout=-1` and `wsl-keepalive active/enabled` on a box *before*
unregistering its task.

:trap: **`VMWP=1` alone does not prove a keepalive works** — the VM may
be up because somebody is using it. Grade the two layers directly.
