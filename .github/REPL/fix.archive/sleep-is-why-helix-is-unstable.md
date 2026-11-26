# Sleep is why helix is unstable — a hibernating box REWRITES ITS CLOCK, and a PT1M supervisor schedules from the new one

Measured 2026-09-12, after the user asked the question that closed three
sessions of chasing symptoms: *"why C01 and C02 Windows nx relay pretty
stable but helix similar ssh relay 2323 always broke? find the root
cause"*, then *"dig into it and find the root cause of helix actually is
far more unstable than the C01-04"*.

This is the ROOT cause. [`fleet-tunnel-restartcount-is-decorative.md`](fleet-tunnel-restartcount-is-decorative.md)
(9.25) and [`starwhenavailable-is-the-other-half.md`](starwhenavailable-is-the-other-half.md)
(9.27) each fixed a real defect in the *supervisor*. Neither could have
fixed this, because the supervisor was never the problem.

## The task definitions are IDENTICAL. The environment is not.

Diffed field by field across both classes — same principal (`S-1-5-18`,
HighestAvailable), same `BootTrigger` + `PT1M`, same `RestartOnFailure
999/PT1M`, same `IgnoreNew`, same OpenSSH 9.5p2, same `relay2.key`
fingerprint, no `ssh_config` on any box. Only the `-R` list differs.

5-day window, same measurement on each box:

| | helixwin | C01win | C02win |
|---|---|---|---|
| sleeps (Kernel-Power id=42) | **10** | 0 | 0 |
| low-power returns | **9** | 0 | 0 |
| clock jumps > 60 s | **9** | 0 | 0 |
| `ssh.exe` age (min) | **20** | 3169 | 2409 |
| Hibernate available | **True** | False | False |
| `standby-timeout-dc` | **0x258** | 0 | 0 |

C01/C02 have held **one unbroken tunnel for 2–3 days**. helix's was 20
minutes old. `powercfg /a` on C01 says every standby state is refused:
*"The system firmware does not support this standby state. The hypervisor
does not support this standby state."*

:hard-rule: **C01–C04 are the CONTROL GROUP, not the good example.** They
carry the identical defect and their hypervisor forbids the trigger that
fires it. A box that never fails is not a box that is correct — and
"helix is the odd one out" was true for a reason nobody had measured.

## Why sleep breaks a PT1M-triggered supervisor specifically

A hibernating box does not merely pause. **It rewrites the clock on wake**,
and Task Scheduler schedules from the *new* time without retro-firing the
ticks it skipped:

```
10:32:04  sleep begins            (Power-Troubleshooter: Sleep Time 10:32:04)
10:33:37  Kernel-Power id=107  "resume"        <- LIES.  Box is still down.
          ... 13 PT1M ticks that never happened.  ZERO events. ...
10:41:53  Kernel-General id=1  system time CHANGED
                               10:33:37 -> 10:41:53   (Time Delta: 496 s)
10:42:05  Power-Troubleshooter "returned from a low power state"
                               Wake Time: 10:42:02    <- the REAL wake
10:47:53  fleet-tunnel id=114  catch-up launch finally fires
```

**A 1-minute trigger produced a 14-minute gap.** The dead zone 10:34–10:47
contains not one scheduler event of any kind — not even the `id=322`
refusals that are the healthy steady state.

:trap: **`Kernel-Power id=107` IS NOT THE RESUME.** It fired at 10:33:37,
**8 minutes before** the machine was actually up. Every latency computed
from `id=107` is too small — including the ones in 9.27's write-up, which
measured 450/52/14 min from `id=107` and therefore understated each one.
Measure wake from **Power-Troubleshooter's `Wake Time`**.

Recovery lag after each resume, all three fixes in force:

```
09-11 14:37 -> 22:07   450 min     (before StartWhenAvailable)
09-12 01:29 -> 02:22    52 min     (after)
09-12 10:33 -> 10:47    14 min     (after)
```

9.27's `StartWhenAvailable` is working — `id=114`'s own text says *"is
started now as required by the configuration option to start the task when
available, if schedule is missed"* — and it cut the lag ~30×. **It cannot
reach zero, because the supervisor's own clock is the thing being
corrupted.** Removing sleep is the root fix; `StartWhenAvailable` is the
belt to those braces. **Keep both.**

## And helix has two ways to lose SSH where C01–C04 have one

helix is the only box carrying a second forward (`-R 11434`), and
`ExitOnForwardFailure=yes` couples them. Measured — a *free* port bound
beside a taken one:

```
-R 2398(free) -R 2323(taken)
  ->  Error: remote port forwarding failed for listen port 2323
  ->  probe 2398: "Session open refused"    # the HEALTHY forward died too
```

The flag is still correct (9.25's reasoning holds). But helix is the jump
host, and per [`ssh-hop-chain-explained.md`](ssh-hop-chain-explained.md):
**if a box's tunnel is down, no config change can reach it** — there is no
address to fix. The least-reachable box was the most likely to sleep.

## The fix — APPLIED 2026-09-12

```powershell
powercfg /hibernate off          # also removes Fast Startup
powercfg /change standby-timeout-ac 0
powercfg /change standby-timeout-dc 0
powercfg /change hibernate-timeout-ac 0
powercfg /change hibernate-timeout-dc 0
```

After, helix's `powercfg /a` is **byte-identical to C01's** — every sleep
state in the NOT-available section.

:WHY_A_STANDALONE_SCRIPT_AND_NOT_ONLY_A_PROVISION_STAGE — user, verbatim:
*"because system update will change such powercfg, so let's make a
standalone ps1 which can fix by parallel fan out to each devbox by
fleet.py"*. A Windows quality/feature update can restore the power
defaults, so this is **not a one-shot bootstrap concern**: it must be
re-assertable across the fleet on demand, without firing the full
provisioner at 31 live boxes just to check a power flag.

| artifact | role |
|---|---|
| `bin/no-sleep.ps1` | the logic; a Windows-side `.ps1` earns its own file |
| `fleet.py nosleep [--fix]` | parallel fan-out, per-box rows (R-FLEET) |
| `bin/provision.ps1` stage 4c | so a NEW box is born correct |

Placed **before** the tunnel stage — a box provisioned in the wrong order
inherits the exact defect this document exists to remove.

### Proven by breaking it on purpose

```
$ powercfg /change standby-timeout-dc 20     # on C02, deliberately
$ fleet.py nosleep
helixwin   True   True   10   OK
C01win     True   True   0    OK
C02win     True   False  0    idle timeout non-zero
VERDICT: FAIL — 1/3 box(es) can sleep: C02win          EXIT=1

$ fleet.py nosleep --boxes C02win --fix   ->  OK        EXIT=0
$ fleet.py nosleep                        ->  PASS 3/3  EXIT=0
```

`SLEPT5D=10` on a PASSing helix is deliberate: it reports sleeps
**already observed**, so a human can tell "fixed just now" from "has been
correct for days". The setting and the outcome are different facts.

## THE TRANSPORT WALL IS PER-BOX — 9.20's ceiling is not a constant

Building the fan-out exposed a second, independent defect that had been
invisible because nobody had sent a large payload to helix.

**`fleet ssh`'s ~12 KB source ceiling (9.20) is a property of the box's
`DefaultShell`, not of Windows.**

```
helixwin   NO HKLM\SOFTWARE\OpenSSH\DefaultShell  -> cmd.exe
           cap ~8,191 chars total   => ~3,050 bytes of source
C01/C02    DefaultShell = pwsh.exe
           cap  32,767 chars        => ~12,000 bytes of source
```

6.6 KB of source = 17,768 encoded chars: fine on C01/C02, and
`The command line is too long.` on helix. Binary-searched the real helix
ceiling at **3,000 src OK / 4,000 src dead**.

:hard-rule: **AND 9.20's STDIN ESCAPE HATCH DOES NOT WORK ON helix.** The
documented fix for the 32 KB wall is a tiny fixed wrapper plus the payload
on stdin. Measured with a **6-byte** payload:

```
C01win    GOT_LEN=6
C02win    GOT_LEN=6
helixwin  <nothing — [Console]::In.ReadToEnd() never sees EOF; HANGS>
```

The box answers a no-stdin command instantly (`ALIVE=YES`), and the hop
itself carries stdin fine (`helixwsl` received all 6 bytes). It is
Windows-side stdin over ssh on *this* box. The verb reported **"NO DATA"**
for a perfectly healthy machine — the "empty result is not a measurement"
trap, produced by the instrument.

**Resolution: send on the command line, but strip the doc comments first.**
The prose is ~66% of `no-sleep.ps1` and none of it needs to cross the wire
(6,649 → 2,252 bytes, which clears even cmd.exe). One source of truth on
disk, a lean payload on the wire, and `fleet.py` raises a clear error
rather than truncating if the body ever outgrows the cap.

## Rules earned

1. **A box that never fails is not a box that is correct.** Compare the
   siblings' *environment*, not just their config. C01–C04 looked like the
   reference implementation and were merely untestable.
2. **Sleep is incompatible with a time-triggered supervisor.** Hibernation
   rewrites the clock; the scheduler schedules from the new one and the
   skipped ticks are simply gone. Remove sleep on any box whose liveness
   depends on a repeating trigger.
3. **`Kernel-Power id=107` is not the resume.** Use Power-Troubleshooter's
   `Wake Time`, or every latency you compute is too small.
4. **A per-box capability is not a fleet constant.** `DefaultShell` silently
   changes the maximum payload by 4×, and the two boxes that worked hid the
   one that could not.
5. **The documented workaround needs its own positive control.** 9.20's
   stdin path is correct everywhere except the one box that most needed it,
   and it failed by hanging — which the caller reported as a dead box.
6. **Re-assert configuration that the OS may reclaim.** Anything an update
   can revert needs a standing audit verb, not just a provisioning stage.

## Residual

- **sv still has no `ClientAliveInterval`** (`ClientAliveInterval 0`,
  `tcp_keepalive_time 7200`) — orphaned reverse listeners persist ~2 h.
  Reproduced with `SIGSTOP`; still the highest-value fleet-wide change, and
  still blocked on a real shell for sv (`relay2` is `command
  port-forwarding` only, so `ssh sv <cmd>` exits 1 **by design**).
- **helix has no `DefaultShell`** — setting it to `pwsh.exe` would lift its
  payload cap 4× and match C01/C02. Not done here: it changes the shell
  every fleet tool lands in, which deserves its own item and its own proof.
- **helix's Windows-side stdin over ssh hangs.** Root cause unknown;
  worked around, not fixed.
- **C01's TaskScheduler Operational log is DISABLED** (`IsEnabled=False`;
  helix has 16528 records, C01 none), so C01's silence is *unmeasured*, not
  proven healthy.

## 2026-10-01 measured: a Dev Center start of a Hibernated helix came back as a COLD BOOT (room task 897c72)

- The control plane only answers from boxes with an az login. This session found two, c00 and c17 (`fleet.py token`); the other 30 or so boxes were logged out.
- 14:15Z `fleet-wake.sh helix` (on c00) -> `start accepted`.
  - A retry gave `DevBoxActionConflict`, which means the start was in flight, not refused.
  - It took about 30 min to go from actionState=Starting to `Running/Started`.
- Inside, via `fleet.py run` (customization, LOCAL SYSTEM):
  - LastBootUpTime 14:27, so the box booted rather than resumed.
  - `query user` -> no user, so there was no logon.
  - Ethernet4 still has 10.18.2.161, with NetworkCategory=Public.
  - It listens on 3389 and 5985, but neither answers from c00, c10 or cj07. Nothing listens on 2200.
  - Outbound works (c10:2200 and internet ok).
- Conclusion: after a cold boot with no logon, WSL has not started; fleet-vm-boot starts at logon. LOCAL SYSTEM cannot start WSL, so ssh down stays down until a HUMAN RDP logon.
- Do not retry the start; it is already Running. The fix is one interactive logon.
- 15:17Z: a logon happened (WSL up 15:17, `ssh helix` ok), which confirms the logon gate.
  - svc still read `ssh down`: the box-side probe took 46 s (tserver DOWN -> tmint 8+30), and recipes.sh cut it at `timeout 40` -> UNREACH.
  - Raised that to 120 s; done_when now passes. helix tserver/alserver DOWN are separate rows.

### 2026-10-01 18:5x — 85790f: hibernate again, this time a warm resume
- At 18:52 az `dev-box show` read powerState=Hibernated, actionState=Stopped, and every port was dark.
- Ran `fleet-wake.sh helix` from c00 and the start was accepted.
- By 18:58, :2200 was answering. WSL uptime read 3:34, i.e. the 15:24 boot survived, so this was a resume, not a cold boot.
- svc ssh row = ok, so no logon was needed this time.
- Telling the two cases apart: after the start, a WSL uptime that predates the wake means a resume (fine). A missing :2200 together with a fresh Windows boot means a cold boot, which needs a human RDP logon (see 801804c).
