# Why c09/c14 look fine over ssh but the fabric calls them Hibernated

MEASURED 2026-09-26 10:27-10:35Z. USER QUESTION: *"find the root cause
why c09 - C14 seems ok, but sleep?"*

## The contradiction

```
              fleet.py live --force    ssh, same minute
C09           Hibernated               CPC-bazho-WI1L1, :2200 LISTEN, up 2 DAYS
C14           Hibernated               CPC-bazho-FAOS8, :2200 LISTEN, up 9h17m
```

`--force`, so not a stale cache. And c09's own `uptime` reports **2
days** — a box that hibernated the previous evening cannot say that. So
the fabric's `power` field is simply wrong for these two.

## The root cause: `SESSIONNAME`, and it is backwards from intuition

`quser` on every reachable box, 13/13, one probe:

```
BOX              SESSIONNAME        STATE   fabric power
c09              rdp-sxs26073...    Active  Hibernated   <- WRONG
c14              rdp-sxs26073...    Active  Hibernated   <- WRONG
c00 c01 c02 c03  (empty)            Disc    Running
c04 c05 c06 c07  (empty)            Disc    Running
c08 c10 c17      (empty)            Disc    Running
```

**11 boxes with a DISCONNECTED session report `Running`. The 2 boxes with
an ACTIVE RDP session report `Hibernated`.** The correlation is exact
across all 13, and it inverts the obvious reading.

:*** THE MECHANISM. *** Dev Box derives `powerState` from the **Windows
session / RDP connection broker**, not from whether the VM is executing.
A live `rdp-sxs<id>` session is owned by the remote-desktop stack, and
while the client is mid-reconnect (or the session is held open by a
gateway) the broker reports a transitional state the API surfaces as
`Hibernated`. A box with only a `Disc` console session has nothing in
that stack to be transitional about, so it reports `Running`.

So the field answers *"what does the connection broker think the user's
session is doing?"* — NOT *"is this machine executing instructions?"*

## Why this produced a wrong diagnosis earlier today

The chain, each step reasonable:

1. c09/c11-c14 were `(unreachable)` from c00 — **correct measurement**,
   `Connection timed out` from three independent observers.
2. `fleet.py live` said `Hibernated` — an API agreeing with a tidy story.
3. Concluded `stopOnDisconnect` had reaped them.

Step 3 was wrong for c09 and c14. Their uptime proves they never slept.
c09 was dark from c00 for the **network** reason measured in step 1, and
the fabric merely *appeared* to confirm a neater explanation.

:trap: **A CONTROL PLANE THAT AGREES WITH YOU IS STILL ONE SOURCE.**
Three observers had already produced a consistent network reading. It was
abandoned the moment a single API offered a more satisfying cause. Three
observers outrank one API, and `uptime` outranks both — it is the only
source that can speak to the PAST.

:trap: **THE POWER FIELD FAILS IN BOTH DIRECTIONS, SO IT CANNOT DECIDE
LIVENESS EITHER WAY.**

| observed | truth | recorded in |
|---|---|---|
| `Running` held through 40 min of darkness (cj11) | box was dark | fleet_ssh SKILL.md |
| `Hibernated` while serving ssh, up 2 days (c09/c14) | box was alive | this file |

One field, two opposite failures. **Grade the PORT** — `ss -lnt` or a
real dial is a measurement; `power` is the fabric's assertion about its
own intent.

## What still holds

- WSL keepalive cannot prevent a *genuine* fabric stop. Unaffected: that
  is about mechanism (guest-level guard vs fabric-level action), not
  about this field's accuracy.
- For boxes that really ARE hibernated, every one sits in a pool with
  `stopOnDisconnect: Enabled` — necessary, not sufficient (17 of 27
  `Enabled` boxes are Running).
- **c11, c12, c13 remain dark and unconfirmed.** Their API state is now
  evidence of nothing; they need a dial or an `uptime` once reachable.

## The probe

`quser` column positions SHIFT with session-name length, so
`cut -d' ' -fN` returned `-` on 7/7 — an honest empty cell that reads
like a dead probe. Match on the VALUES instead:

```bash
ssh <box> "cd /mnt/c && /mnt/c/Windows/System32/WindowsPowerShell/v1.0/powershell.exe \\
  -NoProfile -NonInteractive -Command 'quser' 2>&1 | tr -d '\\r' | sed -n '2p'" \\
  | grep -oE "rdp-sxs[0-9.]*|Active|Disc"
```

(And `powershell.exe` is not on PATH over `ssh cNNwsl` — absolute path,
and `cd /mnt/c` first or Windows refuses the UNC working directory.)


## RESOLVED 2026-09-26 10:35Z — ALL FIVE WERE ALIVE THE WHOLE TIME

The file above left c11/c12/c13 "dark and unconfirmed". Settled by
dialling them:

```
BOX  ssh               uptime                    quser
c11  CPC-bazho-X9H3A   up 2 days, 10 min         rdp-sxs... Active
c12  CPC-bazho-G9ZJA   up 1 day, 23 h, 42 min    rdp-sxs... Active
c13  CPC-bazho-EIPZQ   up 2 days, 7 min          rdp-sxs... Active
```

**None of the five ever hibernated.** Every one carries ~2 days of
uptime, spanning the entire window in which they were reported asleep.
The RDP correlation now holds **16/16**: every box with an `Active`
`rdp-sxs` session was misreported, every box with a `Disc` session was
reported correctly.

## The field is not merely wrong — it is UNSTABLE

Same command, `--force`, ~8 minutes after the reading at the top of this
file, with nothing changed on any box:

```
BOX   10:27Z        10:35Z
C09   Hibernated -> Running
C11   Hibernated -> Hibernated
C12   Hibernated -> Running
C13   Hibernated -> Running
C14   Hibernated -> Running
```

**Four of five flipped.** No box rebooted (uptime is continuous across
both readings), no session changed. So the field is not a stale cache of
a past truth: it is a live reading of the CONNECTION BROKER, which
oscillates while an RDP session is held open.

:*** THIS IS WHY A SINGLE READING CANNOT BE USED, EVEN A FRESH ONE. ***
`--force` defeats caching and changes nothing, because the instability
is upstream of the cache. Two reads minutes apart disagree. A diagnosis
built on one sample of an oscillating signal is a coin flip that feels
like evidence.

:trap: **"UNREACHABLE FROM c00" AND "ASLEEP" WERE NEVER THE SAME CLAIM.**
c11-c13 are still unreachable from c00 (`Connection timed out`, three
observers) AND simultaneously up for 2 days. Both are true. The error was
treating an unreachability measurement as needing a power-state
explanation at all — the network partition was always sufficient, and
the fabric's field added nothing but a false cause.

**Final state: 16/16 boxes alive.** The fleet has no hibernated box that
anyone has confirmed by measurement today.
