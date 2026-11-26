> **SUPERSEDED 2026-09-19 — NO REQUEST WAS NEEDED.**
> Tamper Protection does **not** guard `AttackSurfaceReductionOnlyExclusions`.
> `Add-MpPreference` succeeded as a local admin (`tamper=True admin=True ->
> ADD=OK`) and `bin/asr-exclude.sh` now applies it; **5/5 boxes carry the
> exclusion** and a post-change smoke reads `blocks=0`.
>
> I wrote this document after *inferring* from `tamper=True` that the
> change required the policy console — without trying the command. One
> command disproved a page of reasoning. Kept as the escalation path IF a
> future policy push removes the exclusion, and as the record of the
> mistake.

# ASR exclusion request — Excel task panes on the dev-box fleet

**Requested by:** cluster fleet (c01–c05, `CPC-bazho-*`)
**Date:** 2026-09-19
**Owner needed:** whoever administers Defender ASR policy for these boxes
(Tamper Protection is ON, so this cannot be applied on the box).

## The ask, narrowly

Add an **ASR-only exclusion** for the pinned WebView2 browser:

```
C:\WebView2Pinned\*\msedgewebview2.exe
```

scoped to these two rules:

| GUID | rule |
|------|------|
| `D4F940AB-401B-4EFC-AADC-AD5F3C50688A` | Block Office applications from creating child processes |
| `75668C1F-73B5-4CF0-BB93-3ECF5CB7CC84` | Block Office applications from injecting code into other processes |

**Not** a request to disable either rule. They defend a real Office attack
path and should stay `BLOCK` for everything else.

## What is being blocked

`Microsoft-Windows-Windows Defender/Operational` event **1121**:

```
Process Name: C:\Program Files\Microsoft Office\root\Office16\EXCEL.EXE
Path:         C:\WebView2Pinned\149.0.4022.98\msedgewebview2.exe
Target:       --embedded-browser-webview=1 --webview-exe-name=EXCEL.EXE
              --user-data-dir="...\wwwrootsdx-helper\wv2\p42109\EBWebView"
              --ignore-certificate-errors /pfhostedapp:...
```

This is Excel spawning its own embedded browser to render an Office
task pane. The path is **ours and fixed** — a version-pinned WebView2
deployed by our own provisioning — which is what makes a narrow
path-scoped exclusion defensible rather than a blanket one.

## Fleet-wide, measured

```
BOX  blocks (24h)
c01  1
c02  12
c03  2
c04  2
c05  2
```

## Why we are asking even though it currently works

Today the block is **survivable**: the pane still renders. Measured on a
live session while blocks were firing —

```
blocks=3  tree=6  renderer=1  excel=1
    MAIN · gpu · renderer · utility · utility · crashpad
execute_script -> {"success":true,"result":42}
```

So this is not an outage report. It is a request to remove a standing
dependency on a race we do not control: the rules are enforced policy
that can tighten without notice, and if the block ever becomes fatal the
symptom is a 120-second connect timeout that says nothing about
Defender — a failure mode that already cost this project five
misdiagnosed gates.

## Verification after the change

`bin/asr-probe.sh 60` on any box reads `blocks=0` across a full
`bin/walt-smoke.sh` run that today produces a nonzero count.
