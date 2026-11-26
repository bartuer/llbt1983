# `fleet.py tunnel` audits the CONTAINER, so it reports 5/5 "NO TASK" on a fleet where all 5 have it

MEASURED 2026-09-18, while running plan 12 item 2.3 (idempotence of the
`RELAY` repair). Not a plan-12 defect — `bin/fleet.py` is plan 01's file —
so this is recorded here and handed over rather than fixed in place.

## The symptom

```
$ python3 bin/fleet.py tunnel --boxes c01,c02,c03,c04,c05
BOX        SWA    MI          BOOT  REP    VERDICT
c01        -      -           -     -      NO fleet-tunnel TASK
c02        -      -           -     -      NO fleet-tunnel TASK
c03        -      -           -     -      NO fleet-tunnel TASK
c04        -      -           -     -      NO fleet-tunnel TASK
c05        -      -           -     -      NO fleet-tunnel TASK

VERDICT: FAIL — 5/5 box(es) exposed
```

## The ground truth, from the tier that owns the fact

Same question, asked at `cNNwin` (the WINDOWS tier) with a file-staged probe:

```
c01  SWA=True  MI=IgnoreNew BOOT=1 REP=,PT1M STATE=Running
c02  SWA=True  MI=IgnoreNew BOOT=1 REP=,PT1M STATE=Running
c03  SWA=True  MI=IgnoreNew BOOT=1 REP=,PT1M STATE=Running
c04  SWA=False MI=IgnoreNew BOOT=1 REP=,PT1M STATE=Ready
c05  SWA=False MI=IgnoreNew BOOT=1 REP=,PT1M STATE=Running
```

**Every box has the task.** `NO fleet-tunnel TASK` is false on 5 of 5, and
the relay ports answer `SSH-2.0-OpenSSH_for_Windows_9.5` on all five —
the tunnels those tasks own are *serving traffic* while the audit calls
them absent.

## The cause — R-ALIAS, the repo's single most repeated bug

`v_tunnel` dispatches to the **bare** box name:

```python
p = await asyncio.create_subprocess_exec(
    "ssh", "-o", "BatchMode=yes", box,          # <-- `c05`, not `c05win`
    f"powershell -NoProfile -EncodedCommand {enc}", ...)
```

The bare alias is the **CONTAINER** (`Port 2222` + `ProxyJump cNNwsl`), not
Windows:

```
ssh c05     -> PRETTY_NAME="Microsoft Azure Linux 3.0"   (/.dockerenv exists)
ssh c05win  -> $env:OS = Windows_NT
```

So the audit asks an Azure Linux container to run `powershell`, gets
nothing on stdout, and the `NOTASK` branch absorbs the silence:

```python
line = [l for l in raw.splitlines() if l.startswith(("SWA=", "NOTASK"))]
if not line or line[0] == "NOTASK":        # <-- empty output lands HERE
```

**`if not line` conflates "the task is absent" with "the probe produced no
output".** Those are different facts and only one of them is about the
fleet. This is the same shape as the `-t win` incident that answered from
Linux on 4/4 — and the same shape `box-ready.sh`'s own header warns about.

## Why it went unnoticed

A **uniform** column reads as a fleet-wide truth. 5/5 identical FAIL looks
like a real, systemic gap ("nobody ever registered these tasks") rather
than a probe that cannot answer. It also *agrees with a known real gap* —
`fleet-tunnel-task.ps1` genuinely has zero callers — so the wrong reading
has a plausible story attached, which is what makes it expensive.

:hard-rule: **A uniform column across N boxes is evidence about the PROBE
at least as often as about the fleet.** Sanity-check the tier before
reporting a fleet-wide verdict.

## The fix (plan 01 owns `bin/fleet.py`)

1. **Dispatch to `f"{box}win"`**, not `box`, in `v_tunnel.one()` — a
   scheduled task is a Windows-tier fact and must be asked at that tier.
2. **Do not let empty output mean `NOTASK`.** Distinguish three states:
   `NOTASK` (the probe answered and the task is absent), `UNMEASURED`
   (empty/garbage — the probe failed), and a real settings line. An
   unmeasured field must never be graded as either pass or fail; this is
   the rule `v_tunnel`'s own `@(...)` comment already states for `BOOT`
   ("a blank is not a zero") applied one level up.
3. **Regression-test it with a tier assertion**: have the probe emit
   `$env:OS` alongside its payload and refuse any row where it is not
   `Windows_NT`. That makes the wrong-tier failure self-announcing instead
   of silently green/red.

## A real drift this hid, worth fixing separately

The ground-truth sweep found `StartWhenAvailable=False` on **c04 and c05**
(True on c01–c03). Per `v_tunnel`'s own audit criteria that is a genuine
FAIL — missed ticks are DISCARDED, so a tunnel that dies while the box is
asleep does not come back at the next PT1M. The broken probe reported
those two boxes as failing *for the wrong reason*, which would have made
the real drift invisible the moment the tier bug was fixed and c01–c03
went green.

Repair (idempotent, settings-only — does not touch triggers and does not
restart a live tunnel):

```
python3 bin/fleet.py tunnel --boxes c04,c05 --fix     # after the tier fix
```

## Related

- `fix.archive/fleet-tunnel-restartcount-is-decorative.md`
- `.github/REPL/fix.archive/bootstrap.checklist.md` — the `RELAY` row now
  grades the BANNER, never the task State, for the mirror-image reason:
  the State was measurably wrong while the port was serving (c04,
  `State=Ready` + port 2304 answering `SSH-2.0-`).
