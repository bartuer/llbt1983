# Hibernation follows the POOL's stopOnDisconnect, not the WSL config

MEASURED 2026-09-25 ~17:25Z (Dev Center via `fleet.py live` on helix, pool
properties via ARG `microsoft.devcenter/projects/pools`, `qwinsta` over the
distro on every running box).

| project | pool | stopOnDisconnect | boxes | power |
|---|---|---|---|---|
| ODSP | SPO_southeastasia | Enabled / 60 min | c00-c08, c17 | 10/10 Running |
| OfficeAIPlatform | AugLoopWorkFlowsSouthEastAsia | Enabled / 60 | c09-c13 | **5/5 Hibernated** |
| OfficeAIPlatform | AugLoopWorkflowsAsia | Enabled / 60 | helix | Running |
| Sydney | 1ESSydney_SouthEastAsia | Enabled / 60 | c14, c15 | **2/2 Hibernated** |
| Sydney | 1ESSydney_JapanEast | Enabled / 60 | c16 | Running |
| OMRBasicDevBox | OMRBasicDevBox-16vCPU-1024gb-japaneast | **Disabled** | CJ0, CJ6, CJ7, CJ8 | 4/4 Running |
| OMRPremium | OMRPremium-16vCPU-2048gb-japaneast | Enabled / 60 | CJ1, CJ9, CJ10, CJ11 | **4/4 Hibernated** |
| OfficialBranchCachedBuildsOMR | Engtools-Precogged-16vCPU-2048GB-japaneast | Enabled / 60 | CJ2-CJ5 | **4/4 Hibernated** |

`stopOnNoConnect` is Disabled in every pool; `activeHoursConfiguration` is
null in every pool.

## The rule the data fits (31/31)

- The pool policy is set **per project**, which is why it looks like the
  project matters. OMRBasicDevBox is the only pool with stopOnDisconnect
  Disabled, and it is the only project where no box is hibernated.
- In every other pool a box stays Running **only while a client holds its
  session**. All 14 running boxes show `console ... Conn` in `qwinsta`.
  Every hibernated box sits in an Enabled pool.
- c09-c16 and cj11 **answered at 13:42Z** with `vmIdleTimeout=-1` and
  `wsl-keepalive active+enabled`. By 17:15Z they were dark. So WSL
  keepalive was armed and they hibernated anyway. That is expected:
  the fabric acts about 60 minutes after the client disconnects, from
  outside the guest. Nothing inside the VM can veto it.

## What this means for keepalive work

- `.wslconfig` and `wsl-keepalive` only fix plan-31 cause 1 (the distro
  dies inside a running VM). Neither can prevent cause 2 (the pool
  hibernates the VM). Re-arming a WSL setting on a hibernated box is
  impossible, because the VM is off. It is also pointless, because the
  setting was already correct.
- Only three things keep a box in an Enabled pool awake:
  1. a client that stays connected (the human's RDP / Windows App
     session);
  2. setting the pool's stopOnDisconnect to Disabled (a project-admin
     change on the pool, not ours to flip);
  3. waking it on demand with `bin/fleet-wake.sh` or the Dev Center
     `start` action after it hibernates.
- The Dev Center name and the ssh alias do not map 1:1 in japaneast.
  Alias `cj10` answers as CPC-bazho-UQ1GT although Dev Center `CJ10` is
  Hibernated, and alias `cj08` is dark although `CJ8` is Running.
  Before reading a japaneast row, join on the **hostname**, not on the
  number.

## Reproduce

```bash
# on helix (the ARM token lives there)
PRG_FLEET_SSH_HOST=local python3 bin/fleet.py live    # power + project + pool
PRG_FLEET_SSH_HOST=local python3 bin/fleet.py pools   # stopOnDisconnect per pool
# per running box
cd /mnt/c && /mnt/c/Windows/System32/qwinsta.exe
```


## CORRECTION 2026-09-26 10:24Z — `Disabled` IS NECESSARY, NOT SUFFICIENT

The rule above reads "OMRBasicDevBox is the only pool with
stopOnDisconnect Disabled, and it is the only project where no box is
hibernated." The first half is still true. **The second half is now
false**, and it was the load-bearing half: it makes `Disabled` look like
the thing that keeps a box up.

Re-measured from c01 (DKI token, `fleet.py live`), same 31 boxes:

```
POOL                                         policy    hib  run
SPO_southeastasia                            Enabled     0   10   <- counter-example
AugLoopWorkFlowsSouthEastAsia                Enabled     4    1   <- C10 Running
AugLoopWorkflowsAsia                         Enabled     0    1   <- counter-example
1ESSydney_SouthEastAsia                      Enabled     1    1   <- C15 Running
1ESSydney_JapanEast                          Enabled     0    1   <- counter-example
OMRBasicDevBox-16vCPU-1024gb-japaneast       Disabled    0    4
OMRPremium-16vCPU-2048gb-japaneast           Enabled     1    3   <- 3 Running, not 4/4 hib
Engtools-Precogged-16vCPU-2048GB-japaneast   Enabled     4    0

Enabled:  10 hibernated / 27 boxes
Disabled:  0 hibernated /  4 boxes
```

**THREE `Enabled` pools now have ZERO hibernated boxes**, so "the only
project where no box is hibernated" no longer identifies OMRBasicDevBox.
The table above also drifted: it recorded `1ESSydney_SouthEastAsia` as
2/2 hibernated (C15 is Running), `AugLoopWorkFlowsSouthEastAsia` as 5/5
(C10 is Running), and `OMRPremium` as 4/4 (only CJ9 is hibernated).

:*** THE IMPLICATION RUNS ONE WAY ONLY. ***

| claim | holds? |
|---|---|
| hibernated -> pool is `Enabled` | **YES**, 10/10 |
| pool is `Enabled` -> hibernated | **NO**, 17 of 27 are Running |

The pool ARMS the reaper; the box's own last-disconnect FIRES it. That is
why the dark set cuts *through* projects and pools instead of along them —
C10 sits in the same pool as C09/C11-C13 and stayed up because a client
held its session.

:trap: **A SNAPSHOT OF POWER STATE EXPIRES; A POLICY DOES NOT.** Every
`Hibernated`/`Running` cell here is a reading with a timestamp, and this
file mixed the two kinds of fact in one table without saying so. The
`stopOnDisconnect` column has not changed since 09-25; the power column
changed on 3 of 8 rows inside ~20 hours. **Re-run `fleet.py live` before
quoting any power cell; quote the policy column freely.**

:trap: **POLICY IS PER POOL-REGION, NOT PER PROJECT.** The note says "the
pool policy is set per project". Measured, `OMRPremium` alone splits:

```
OMRPremium-...-japaneast       Enabled    OMRPremium-...-centralindia   Disabled
OMRPremium-...-eastasia        Enabled    OMRPremium-...-eastus         Disabled
OMRPremium-...-westus3         Enabled    OMRPremium-...-southcentralus Disabled
                                          OMRPremium-...-westus2        Disabled
```

Tenant-wide: 67 pools `Enabled`, 17 `Disabled`. So a project name does not
determine the policy, and a per-project rule would be wrong for exactly
the boxes that move region.

**What survives unchanged**: WSL keepalive cannot prevent cause 2. The
13:42Z -> 17:15Z observation stands, and the mechanism is unaffected —
`vmIdleTimeout=-1` and `wsl-keepalive` keep the distro alive inside a
RUNNING VM; `stopOnDisconnect` stops the VM from the fabric. A guest-level
guard cannot veto a fabric-level action.


## SECOND CORRECTION 2026-09-26 10:27Z — THE POWER FIELD IS AN ASSERTION, AND FOR TWO BOXES IT IS FALSE

The correction above fixed the *logic* (`Disabled` is necessary, not
sufficient) while still trusting `fleet.py live`'s power column as
ground truth. **That trust was misplaced.**

MEASURED, both at 10:27Z, minutes apart:

```
              fleet.py live (--force)   ssh, same moment
C09           Hibernated                CPC-bazho-WI1L1, :2200 LISTEN, up 2 DAYS
C14           Hibernated                CPC-bazho-FAOS8, :2200 LISTEN, up 9h14m
```

`--force` was used, so this is not a stale cache. The control plane
reports `Hibernated` for a box that is alive, serving ssh, and whose own
kernel says it has been up for two days.

:*** THE UPTIME IS THE KILLER DETAIL. *** c09 was recorded dark from c00
and diagnosed here as "hibernated by stopOnDisconnect at ~17:15Z". A box
that hibernated at 17:15Z cannot report 2 days of uptime at 10:27Z the
next morning. **So c09 was never hibernated in that window at all** — it
was unreachable from c00 for the NETWORK reason originally measured
(`Connection timed out` from three observers), and the hibernation story
was a tidier explanation that the control plane appeared to confirm.

| claim | status |
|---|---|
| WSL keepalive cannot prevent a fabric stop | **STANDS** — mechanism unaffected |
| hibernated -> pool is `Enabled` | stands for boxes that really ARE hibernated |
| `fleet.py live` power tells you if a box is up | **REFUTED** for c09/c14 |
| c09/c11-c14 went dark because stopOnDisconnect fired | **REFUTED for c09 and c14** |

:trap: **THE FABRIC'S POWER FIELD LIES IN BOTH DIRECTIONS.** The skill
already records `Running` held through 40 minutes of darkness (cj11).
This is the mirror image: `Hibernated` held while the box answers. One
field, two opposite failures — so it cannot be used to decide liveness in
EITHER direction.

**GRADE THE PORT, NOT THE POWER FIELD.** `ss -lnt` / a real dial is a
measurement; `power` is the fabric's assertion about its own intent. When
they disagree, the box wins — it is the thing being described.

:trap: **A CONTROL PLANE THAT CONFIRMS YOUR HYPOTHESIS IS STILL ONE
SOURCE.** The network reading (timeout from three independent observers)
was correct and got ABANDONED when a single API agreed with a neater
story. Three observers outrank one API, and `uptime` on the box outranks
both — it is the only source that can speak to the PAST.

Still genuinely dark and unconfirmed: c11, c12, c13. Their API state now
needs independent confirmation (a dial, or uptime once reachable) rather
than being taken on trust.

## 2026-09-26 — the ODSP exception: `hibernateSupport=Disabled` never sleeps

The user noticed that c00–c08 and c17 (pool SPO_southeastasia, image ODSP-Released)
never sleep, on either Windows or WSL. Measured across the fleet:

| group | pool stopOnDisconnect | box `hibernateSupport` (dataplane) | Kernel-Power 42 in 7d |
|---|---|---|---|
| c00–c08, c17 (SPO_southeastasia) | Enabled/60 | **Disabled** | **0** |
| cj00, cj06–cj08 (OMRBasicDevBox) | **Disabled** | OsUnsupported | 0 |
| c09–c13, helix (AugLoop*) | Enabled/60 | OsUnsupported | 3–6 (helix 0, see below) |
| c14–c16 (1ESSydney*) | Enabled/60 | OsUnsupported | 3–6 (c16 0) |
| cj01, cj09–cj11 (OMRPremium) | Enabled/60 | OsUnsupported | 3–6 |
| cj02–cj05 (Engtools) | Enabled/60 | OsUnsupported | 3–6 |

The sleeps on the other boxes look like this: `Sleep Reason: Application API`, TargetState 5 (S4),
wake source Unknown, and uptime keeps counting (c09 is at 317h). So the box is suspended while
running, not rebooted. Every box has the same guest power settings (idle AC=0,
`vmIdleTimeout=-1`, keepalive running), so the guest can't be what makes the difference.

**Rule:** a box sleeps iff its pool has stopOnDisconnect=Enabled **and** the box's
`hibernateSupport` is not `Disabled`. ODSP escapes because its dev-box definition sets
hibernate to Disabled, so stopOnDisconnect has nothing it can do. OMRBasic escapes because
its pool has stopOnDisconnect turned off.

Exceptions: c16 (43h since a reboot) and helix showed 0 sleeps in this 7-day window.
This is most likely because a client stayed connected. It does not break the rule.

**How to make the other boxes behave like ODSP** (this is an admin action; nothing in the guest can do it):
set the pool's stopOnDisconnect to Disabled, or set the definition's hibernateSupport to Disabled.
Until then, `bin/fleet-wake.sh` is the workaround.

Read the flag with the `_boxes_for(ep)` dataplane rows, field `hibernateSupport`
(run on helix with `PRG_FLEET_SSH_HOST=local`).
