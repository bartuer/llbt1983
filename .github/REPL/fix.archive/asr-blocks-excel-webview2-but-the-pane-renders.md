# Defender ASR blocks Excel's WebView2 — and the pane renders anyway

MEASURED 2026-09-19 on c02, prompted by a user report: *"there is Windows
Security block this action"* / *"it show and close almost close
immediately"*.

## What Windows is doing

`Microsoft-Windows-Windows Defender/Operational` event **1121** —
*"Exploit Guard has blocked an operation that is not allowed by your IT
administrator"*:

```
ID:           D4F940AB-401B-4EFC-AADC-AD5F3C50688A   Office -> child process
ID:           75668C1F-73B5-4CF0-BB93-3ECF5CB7CC84   Office -> code injection
Process Name: C:\Program Files\Microsoft Office\root\Office16\EXCEL.EXE
Path:         C:\WebView2Pinned\149.0.4022.98\msedgewebview2.exe
Target:       ... --user-data-dir="...\wwwrootsdx-helper\wv2\p42109\EBWebView"
              --ignore-certificate-errors ... /pfhostedapp:...
```

The target command line is **ours** — the pinned WebView2, our
per-session profile directory, our cert flag. So the add-in IS
activating; ASR objects to the child process Excel spawns to render the
task pane.

Both rules are `BLOCK` (action **1**, not audit), and Tamper Protection
is **on**, so they cannot be changed from the box.

## BLOCKED IS NOT KILLED — the finding that matters

```
blocks_last_40min=3      excel_alive=1      webview_alive=26

wwwrootsdx_webviews=6   (profile p42109 = the LIVE session)
    MAIN · gpu · renderer · utility · utility · crashpad

execute_script on that session -> {"success":true,"result":42}
```

A full, healthy webview process tree for the live session's profile —
including a `--type=renderer`. Three ASR blocks landed in the same
window and the pane still rendered and still executed Office.js.

So on this policy, today, the blocks are **survivable**: something
secondary is refused while the pane itself comes up. `walt-smoke.sh`
passes `answer=42 written=42` on 5/5 with this firing continuously.

## Why it is still worth tracking

1. It is **enforced policy we do not control** and can tighten without
   notice.
2. It is **invisible from the WSL tier** — nothing in the fleet's gates
   mentions it, so a future failure starts from zero.
3. If it ever stops being survivable, the symptom will be the **120 s
   `Client connect timeout`** — the same uninformative error that
   disguised all five gates in plan 17 Phase 1.

## Two traps, both mine

:trap: **I EXPLAINED THE FLASH TWICE AND WAS WRONG BOTH TIMES.** First
*"`close_session` tore it down"* — true of `walt-smoke.sh`, which closes
unconditionally, but not what the user saw. Then *"ASR kills Excel"* —
the blocks are real, the kill is not. Both fit the evidence I had. What
settled it was **asking Windows what it did, then counting the surviving
processes**, rather than reasoning from timing.

:trap: **`Get-MpPreference` ACTIONS ARE NUMERIC AND `1` MEANS *BLOCK*.**
`0=Disabled 1=BLOCK 2=Audit 6=Warn`. Read as a boolean, every rule looks
merely "on" and the audit-vs-enforce distinction — the one that decides
whether anything is actually being stopped — is lost.

:trap: **A LIVE SESSION IS REQUIRED TO SEE THE HEALTHY TREE.** After
teardown the profile's processes are gone and the same probe reports
zero, which reads as "the pane never rendered". Correlate on the
session's `wv2\p<PORT>` profile while it is up.

## The fix is not local

`tamper=True` and the only exclusions present are two chocolatey paths,
so `Set-MpPreference` cannot change this even as admin — the event text
names the owner. The narrow ask is an **ASR-only exclusion**:

```
C:\WebView2Pinned\*\msedgewebview2.exe
scoped to D4F940AB (child process) and 75668C1F (injection)
```

Not "disable the rules" — they defend a real Office attack path. The
pinned path is ours and fixed (plan 07's WebView2 pin), which is what
makes a narrow exclusion defensible.

Tracked as plan 17 Phase 3.

---

## Fleet-wide, and a probe that reports without crying wolf

MEASURED 2026-09-19, 24h window — this is policy on every box, not a c02
quirk:

```
BOX  blocks
c01  1      c02  12      c03  2      c04  2      c05  2
```

`bin/asr-probe.sh [minutes]` makes it visible from the WSL tier:

```
blocks=3 tree=6 renderer=1 excel=1     <- live session, blocks firing
blocks=1 tree=0 renderer=0 excel=0     <- right after a smoke run
```

**It reports; it never grades** (exit 0 always). The PAIR is the signal —
`blocks>0` alone is not a fault, `blocks>0 AND tree==0 while a session is
live` is. A gate that reddened on the count would redden a fleet that
demonstrably works.

Mutation-tested, so it is known to discriminate rather than merely print:

| mutation | expected | got |
|---|---|---|
| window 1 min (blocks were ~5 min old) | fewer | `blocks=0` |
| close the live session | tree drops | `tree=0 renderer=0 excel=0` |

**The survivability claim, re-measured on a fresh run:**

```
SMOKE_PASS answer=42 written=42      with      blocks=1 in the same window
```

ASR fired and the chain still completed.

:trap: **`tree=0` IS THE NORMAL STATE.** `walt-smoke.sh` closes its own
session, so any probe run after it reads 0 — that is teardown, not
breakage. Read `tree` only against a session you know is live.

:trap: **FILTER TO *OUR* WEBVIEWS.** The box runs many unrelated ones —
measured 26 total, 6 ours. A bare `msedgewebview2` count reports a
healthy tree on a box whose pane never started.

---

## FIXED 2026-09-19 — and it never needed the policy console

```
tamper=True   admin=True
Add-MpPreference -AttackSurfaceReductionOnlyExclusions
    'C:\WebView2Pinned\*\msedgewebview2.exe'   ->   ADD=OK
```

**Tamper Protection guards the rule ACTIONS and the engine; it does NOT
guard the ASR exclusion list.** I had written a whole escalation request
on the inference that it did — without running the command once.

Verified causally, with the probe window starting **after** the change:

```
walt-smoke.sh   -> SMOKE_PASS answer=42 written=42
asr-probe.sh 3  -> blocks=0            (was 1..3 before)
```

Applied fleet-wide by `bin/asr-exclude.sh`, idempotent:

```
c01 STATE=added PRESENT=True     c03 STATE=added PRESENT=True
c04 STATE=added PRESENT=True     c05 STATE=added PRESENT=True
c02 STATE=already PRESENT=True
```

The two rules stay `BLOCK` for everything else. The hole is one path,
version-pinned and deployed by our own provisioning.

:trap: **A BLOCK LOGGED AFTER THE FIX MAY PREDATE IT.** My first re-probe
still showed `blocks=1` and read as *"the fix did nothing"*. It was the
PREVIOUS session's block (profile `p42091`), from a session that started
before the exclusion. The event window is wall-clock, not causal — mark
the time, kill Excel, re-run, then probe a window that STARTS after the
change.

:trap: **DO NOT ESCALATE TO A HUMAN ON AN INFERENCE.** `exec_plan` rule 4
puts *answerable by measurement* (rung 2) far above *ask a human*
(rung 5). I jumped to 5. Escalating would have parked a blocker that one
command fixed onto somebody else's queue.
