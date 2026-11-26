# Four gates between `start_session` and a loaded pane — three fixed, one open

MEASURED 2026-09-18 on c02 (plan 17 W1.1b). Every gate produced the
**identical** error, which is why they could only be separated one at a
time:

```
pane for session N did not connect within 120000 ms
(Client connect timeout: the pane never called back -- classify a
 blocking Windows trust/add-in dialog before treating this as capacity)
```

## The gates, in the order Excel hits them

| # | gate | symptom when shut | status |
|---|---|---|---|
| 1 | manifest registered with a **WSL path** | `Test-Path` False; add-in never appears | **FIXED** (`8a323a2`) |
| 2 | workbook handed to Excel as a **POSIX path** | window title `Excel` — start screen, no workbook | **FIXED** (`a4ed6e2`) |
| 3 | pid resolved by splitting a POSIX path on `\` | `could not resolve the Windows pid` | **FIXED** (`a4ed6e2`) |
| 4 | **Protected View** on the `wsl.localhost` UNC | title `... - Protected View - Excel`; add-ins blocked | **FIXED as BOX STATE**, not code |
| 5 | pane still never calls back | same 120 s timeout | **OPEN** |

## What each fix actually changed, verified

**Gate 1.** `manifestPathFor` returned ONE string used by two consumers in
different namespaces — `writeFile` (runs in WSL) and `buildRegisterScript`
(read by Excel). Now returns `{posix, win}`. Verified live:

```
path=C:\Users\bazhou\AppData\Local\Temp\wwwrootsdx-helper\1.<guid>.xml  exists=True
```

(previously `exists=False` on a `/tmp/...` value).

**Gate 2.** The workbook path went to Excel's command line unconverted.
The proof is the window title, read from session 2:

```
before   title=Excel                            <- start screen, NO workbook
after    title=walt-valid.xlsx - Excel
```

`posixPathToWin` maps `/mnt/<drive>/…` purely and falls back to
`wslpath -w` for WSL-filesystem paths (`/home`, `/tmp`), which have no
drive-letter form at all — they are reachable from Windows only as
`\\wsl.localhost\<distro>\…`. It **fails closed**: an unconvertible path
throws rather than launching Excel with something it cannot open.

**Gate 3.** `resolveWindowsExcelPid` did `workbookPath.split('\\')`, which
on a POSIX path returns the whole string, so the `-like` pattern never
matched. Fixed by passing the Windows spelling and splitting on both
separators.

**Gate 4 is not a code fix and must not be made one.** A
`\\wsl.localhost\…` UNC is an untrusted network zone, and Excel disables
all add-ins in Protected View. Cleared by adding a trusted location:

```
HKCU\Software\Microsoft\Office\16.0\Excel\Security\Trusted Locations
  \LocationWWWROOTSDX   Path=\\wsl.localhost\Ubuntu\home\bazhou\
                        AllowSubfolders=1
  (parent)              AllowNetworkLocations=1
```

:trap: **`AllowNetworkLocations=1` IS REQUIRED OR THE ENTRY IS IGNORED.**
A UNC trusted location without it is silently inert — the entry exists,
looks correct, and does nothing.

This is per-user box state, so it belongs in the fleet provisioner, not in
`wwwrootsdx`. Recording it here because a fresh box will reproduce gate 4
exactly and the symptom names nothing.

## The two measurement traps that made this expensive

:trap: **STALE EXCEL PROCESSES POISON PID RESOLUTION.** After gate 4 was
cleared the log still reported `excel pid=29304` — the OLD Protected-View
instance, because `-like '*leaf*'` matches ANY Excel whose command line
contains that workbook name, and failed sessions leave theirs running.
The fleet had **4 concurrent Excels**. Kill them all before any run whose
result you intend to believe; `excel=1` is part of the precondition, not
an afterthought.

:trap: **SESSION 0 CANNOT SEE THE WINDOW TITLE, AND THE TITLE IS THE
DIAGNOSIS.** Every gate above was identified from the window title, which
is only visible from session 2 (via WSL interop as the desktop user). Over
ssh (`nx`, session 0) `Get-Process | Where MainWindowTitle` returns
nothing at all — an empty list that reads as "no windows", which is how
gates 2 and 4 stayed invisible for hours. The probe:

```bash
sudo -u bazhou /mnt/c/Windows/System32/WindowsPowerShell/v1.0/powershell.exe \
  -NoProfile -NonInteractive -File "$(wslpath -w script.ps1)"
```

`EnumWindows` + `GetWindowText` via P/Invoke lists them; `Get-Process`
alone is not enough because a window can belong to a process whose
`MainWindowTitle` is empty.

## What is still open (gate 5)

With ONE clean Excel, the correct pid, the workbook open, Protected View
gone, and a readable manifest, the pane still does not call back. The next
candidates, none yet measured:

- the add-in is registered but not *activated* — `WEF\Developer` makes it
  available, it may still need to be inserted/enabled for the session;
- the pane's webview cannot reach `https://127.0.0.1:<port>` from inside
  Excel even though PowerShell can (different process, different proxy /
  loopback-exemption rules for AppContainer);
- a trust prompt that `EnumWindows` did not catch because it is owned by a
  process we are not enumerating.

The honest state: **four real defects were found and fixed, and the
original symptom is unchanged.** That is worth saying plainly rather than
implying the last commit fixed the feature.

---

# GATE 5 NARROWED (2026-09-19): the WORKBOOK must reference the add-in

`manifest.ts` states the rule in its own header and it is the half nobody
implemented:

> **BOTH halves are required: the manifest declares the auto-show extension
> point, the workbook REFERENCES it.**

Registering under `WEF\Developer` only makes the add-in **AVAILABLE** (it
appears under *Insert > My Add-ins*). Nothing opens it. The opener is an
OOXML part inside the workbook:

```
xl/webextensions/webextension1.xml     <- references the session GUID,
                                          Office.AutoShowTaskpaneWithDocument=true
xl/webextensions/taskpanes.xml
xl/webextensions/_rels/taskpanes.xml.rels
+ an Override in [Content_Types].xml
+ a webextensiontaskpanes Relationship in _rels/.rels
```

**`service/src/workbook-fixture.ts` already builds exactly this** — and has
**no production caller** (`rg buildFixture` finds only a doc reference).
It is reachable only for workbooks the code GENERATES, while
`start_session`'s whole contract is that the caller names their own.

`excel-discovery.ts` documents the missing step — *"the per-session
sideload workbook copy — never the user's original"* — and `OPERATING.md`
promises it to users. **No code creates that copy.** So every real session
opens a workbook with no webextension, and the pane can never auto-show.

## Measured, with the halves forced to match by hand

The GUID is random and generated AFTER the workbook is chosen, so the
reference cannot be pre-baked — which is why this needs a per-session
copy. To test the hypothesis without that code, I pinned a GUID and drove
the pieces manually:

| step | result |
|---|---|
| inject the 3 parts + 2 rels edits into the workbook | 12 parts, both rels confirmed |
| start a standalone pane listener | `PORT=43679` |
| build + register a manifest for the SAME guid | `registered`, `exists=True` |
| open the workbook | `walt-autoshow.xlsx - Excel`, no Protected View |
| **did the pane connect?** | **NO — zero established connections to :43679** |

So the webextension is **necessary but NOT sufficient**. Gate 5 is still
open, and the missing copy step is now a *separate* confirmed defect
rather than the explanation.

:trap: **STALE `WEF\Developer` ENTRIES ACCUMULATE AND POINT AT DELETED
FILES.** Measured: 2 entries, one `exists=False` from a dead session.
Nothing prunes them. A reader checking "is the add-in registered?" can see
a `True` for a *different* session's GUID and conclude wrongly.

:trap: **`buildZip` in `workbook-fixture.ts` writes STORED entries only,
while real Excel `.xlsx` files are DEFLATED (measured: method 8).** A
production injector cannot round-trip through it without an inflate step —
which is why the fix is a copy-with-injection, not a rebuild.

## Still unexplained

The add-in is registered, its manifest file is readable by Windows, the
workbook references it with auto-show on, Excel opens the workbook
untrusted-view-free, and the pane never dials its listener. Remaining
candidates, unmeasured:

- Office's WEF **cache** (`%LOCALAPPDATA%\Microsoft\Office\16.0\Wef`,
  confirmed present and populated) serving a stale/negative entry;
- the manifest's `SourceLocation` host/port not matching the listener the
  pane must reach *from Excel's own process*;
- an activation step beyond registration that `Insert > My Add-ins` would
  perform and nothing does headlessly.
