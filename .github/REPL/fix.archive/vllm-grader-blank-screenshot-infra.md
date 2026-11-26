# VLLM_Check grades blank pictures: the screenshot infra bug (AL plan 06)

Plan: `/workspace/augloop-workflows/.github/REPL/06.vllm.blank.screenshot.org.txt`
(branch `dki_research/al_wsl_build`).  Measured on cj08, 2026-11-10/11.

## TL;DR

| layer | bug | fix | sha |
|---|---|---|---|
| oatest Windows grader (Chi's DSF eval) | xlwings `CopyPicture` tiles come out **blank** (74 colours = grid + headers only); VLLM_Check reuses the cached tiles, so the judge answers "the snapshots do not show ..." and the row fails | ours: never use cached tiles, render fresh via office.js `Range.getImage()` on the box wserver.  theirs: upstream PROSE `USE_OFFICEJS_SCREENSHOTS=true` | AL `f79518ff` (evnshim) |
| evnshim -> wserver pane transport | `getImage` result > ~1 MB in one socket.io frame is dropped (`maxHttpBufferSize` 1e6) -> `execute ... did not settle within 60000 ms` -> NOVIS | `_big`: run inside an async IIFE, park JSON in `globalThis.__evnR`, read back in 500 kB `console.log` slices | AL `f79518ff` |
| judge input size | range image 1731x18459 -> 31735 patches, judge refuses > 30000 | `_fit`: downscale images > 24 Mpx | AL `f79518ff` |
| concurrent sessions | 3 parallel sessions -> `pane did not connect within 120000 ms` | one `start_session` retry, `--workers 2` | AL `f79518ff` |
| **wserver autoshow (this file's main finding)** | workbook saved with the selection **inside a PivotTable** -> Excel docks the PivotTable Field List -> the auto-show add-in pane never instantiates (no WebView2 child) -> `PaneTransportError connect_timeout` -> NOVIS | session copy sets `<workbookPr hidePivotFieldList="1"/>` | wwwrootsdx `8b222ba` |

Tools: `cluster/.github/skills/askbench/cihc/vllm-regrade.py` (`9d97437a`, `--shard i/N` in `d8602d79`).

## 1. The symptom: the 'with' arm's VLLM pass rate collapsed

Chi's DSF eval zips (`/workspace/dataset/dshc/chiz.DSFEval20261110/{With,Without} latest prompt change/`)
carry `screenshots/<stem>/*.png` made by the oatest Windows grader (xlwings `CopyPicture`).
VLLM_Check (`workbook.py get_cached_snaps`) feeds those cached tiles to the judge and never re-renders.

Tile census, blank = < 200 colours below the 5 % header band (every blank tile has EXACTLY 74 colours;
a clean CopyPicture tile has >= 1.4 k):

| run  | arm     | bench | blank/tiles  | VLLM_Check pass |
|------|---------|-------|--------------|-----------------|
| m57h | with    | rb    | 406/414 98 % | 23/102 |
| 9bj7 | with    | rb    | 406/414 98 % | 23/102 |
| q58r | with    | cb    | 477/477 100 %|  6/27  |
| 17jp | with    | cb    | 405/450 90 % |  4/28  |
| h7bk | without | cb    | 564/577 98 % |  6/40  |
| vj8h | without | rb    | 241/504 48 % | 39/136 |
| iyyo | without | cb    |  78/289 27 % |  4/19  |
| 8y9j | without | rb    |   0/226  0 % | 29/68 (43 %) |

=> the 'with' decline is mostly the **renderer**, not the prompt.  Judge text on blank rows:
"the snapshots do not show ..." -> false.  8y9j (0 % blank) is the control.

Upstream PROSE (`excel_evaluation` 1023.2/1029.3, `workbook/sheet2Img.py`) already has both cures:
a blank retry (`_is_image_blank` needs 99.9 % white; these tiles are ~92 % -> missed) and an office.js
renderer (`getIntelligentImages_officejs`, "immune to the blank white bug"), opt-in on Windows via
`USE_OFFICEJS_SCREENSHOTS=true`.  On Linux `Workbook.use_officejs` is already True (provider "remote")
but no remote endpoint is configured -> no images -> NOVIS.

## 2. Our grader: office.js renders via the box wserver (A.1 + B.3)

`augloop-workflows/utils/eval-vnext/src/scripts/prose_wserver/evnshim.py` routes
`officejs_selector.get_officejs_capability` and `sheet2Img.officejs_execution_available` to the
wserver capability (`_WCap`, the same session code as `officejs_check`).  evnlocal stages only the
xlsx (no `screenshots/`), so VLLM_Check always renders fresh from the real workbook.

First rows of the regrade then showed 5/13 NOVIS, three distinct transport causes:

1. **1 MB frame cap.**  `getImage` + `JSON.stringify` on `'Disney_Production Data'!A1:I50` = 1.5 s
   with only `console.log(length)`; the same script hangs 60 s whenever the execute's completion
   value or a log line is > ~1 MB (900 kB ok, 1.1 MB hangs).  wserver pane socket.io default
   `maxHttpBufferSize` 1e6 (`wwwrootsdx pane-transport.ts:138`) drops the frame silently.
   Fix `_big`: async IIFE (completion = undefined), JSON kept in `globalThis.__evnR`, read back in
   500 kB slices between `EVNC` markers (telemetry lines share stdout).  Case 97 NOVIS -> pass.
2. **Judge patch cap.** 1731x18459 -> 31735 patches > 30000 -> refusal.  `_fit` downscales > 24 Mpx.
3. **Parallel sessions.** 3 at once -> `pane did not connect within 120000 ms`.  One retry, 2 workers.

## 3. The infra bug: PivotTable Field List steals the pane (wserver 8b222ba)

### Symptom
After B.3, case `*-82` (m57h) failed **every** time: `start_session` -> `PaneTransportError
connect_timeout` after ~2 min.  service.log: `naa.relay.bridge OK` and then nothing -- no
`naa.relay.targets`.  The failure rate in service.log rose from 02:2x onward; that read like wserver
degradation and was not: more pivot workbooks were being hit.

### Ruled out (each measured, each still failing)
| hypothesis | test | result |
|---|---|---|
| a pre-existing webextension in the workbook collides | strip every `xl/webextensions/*` (`/tmp/p82s.xlsx`) | still fails |
| external defined name `Print_Fcst [0]!...` prompts | remove it (`/tmp/p82n.xlsx`) | still fails |
| a modal dialog blocks Excel | EnumWindows (`C:\Windows\Temp\wins.ps1`) | only XLMAIN, Excel responsive and idle |
| wserver injected bad parts | diff the prepared copies in `%TEMP%\wwwrootsdx-helper` ok vs fail | identical |
| WebView2 runtime | 154.0.4258.48 in `Program Files (x86)\Microsoft\EdgeWebView`, same on ok cases | not it |

### The decisive observation
`Get-CimInstance Win32_Process`: a working Excel has `msedgewebview2` children; the failing Excel
has **none**, and the CDP port never listens.  The task pane is never instantiated -- so nothing
on the wserver side can ever connect.

### Root cause
The workbook was saved with its **active cell inside a PivotTable** (A3:AE27).  On open, Excel docks
the **PivotTable Field List** in the right task-pane slot, and the auto-show webextension pane
(the one wserver relies on) never starts.

| variant of case 82 | starts |
|---|---|
| original | 0/N |
| selection moved to AH1 (`/tmp/p82sel.xlsx`) | 2/2 |
| `workbookPr hidePivotFieldList="1"` (`/tmp/p82h.xlsx`) | 2/2 |

### Fix
`wwwrootsdx/service/src/windows-helper/workbook-autoshow.ts`: new exported
`hidePivotFieldList(xml)`; `copyWorkbookWithAutoShow` rewrites `xl/workbook.xml` through it.
It forces `hidePivotFieldList="1"` on an existing `<workbookPr>`, or inserts `<workbookPr .../>`
in schema order (after `fileSharing`, else `fileVersion`, else `<workbook>`).
It is **display-only**: cell values, formulas, pivots and charts are untouched, and it only
touches wserver's session copy, never the caller's file.

Tests: `service/tests/workbook-autoshow.test.ts` 6/6; full suite 458/460 (the 2 port tests,
tcp-port and windows-port-allocation, fail identically without the change).
After rebuild + `request-restart --force` on cj08: original case 82 starts 2/2, s81 still OK.

## 4. Why it matters beyond the regrade

Any wserver user that opens an arbitrary customer workbook (OfficeAgent DSF turns, officejs_check,
VLLM_Check) hits this on every workbook whose saved selection is in a pivot.  The result looked
like a flaky pane (`connect_timeout`) -- retries never help because the cause is deterministic
per workbook.

## 5. Lessons

- **A deterministic per-input failure that looks like flakiness**: the same case failing N/N while
  neighbours pass is the signal to diff the INPUT, not to add retries.
- **Check the process tree before the protocol.**  No `msedgewebview2` child = the pane never
  existed; every socket-level hypothesis was moot.
- **A rising failure rate over a run is not proof of degradation** -- check whether the input mix
  changed.
- **Cached artefacts lie**: VLLM_Check grading the cached CopyPicture tile measured the renderer,
  not the agent.  Render fresh from the workbook.

## 6. Status / reproduce

```bash
R=/workspace/cluster/.github/skills/askbench/cihc/vllm-regrade.py
Z='/workspace/dataset/dshc/chiz.DSFEval20261110/With latest prompt change/20261107-043223-m57h-repeat-1-regressionbench.zip'
python3 $R --zip "$Z" --case gpt61-sol-default-82            # one case
python3 $R --zip "$Z" --workers 2 --shard 3/10               # one shard of a fleet split
# last line: VLLM n= chi_pass= ours_pass= NOVIS= ERR= BLANKREASON=
```

Partial m57h after the fix (cj08, 2026-11-11 04:4x, 40/102 rows): 0 rows with no tiles,
ERR 0, chi_pass 6 vs ours_pass 20.  Full B.2 numbers (m57h, 8y9j, q58r, iyyo; 10-box split)
land in plan 06 MEASURED.  Fleet rollout of wserver `8b222ba` rides plan 161
(`archive/wwwrootsdx.tar.gz` rebuild).
