# Why the WSL-path manifest bug exists: the fix was written, and one caller missed it

MEASURED 2026-09-18 in `/workspace/wwwrootsdx` (git + source). Answers
"why did we introduce such a bug?" for the finding in
`walt-manifest-registered-with-a-WSL-path.md`.

## It is not an oversight — the correct function EXISTS, 34 lines away

`service/dist/src/windows-helper/runtime-deps.js` defines **two** state-dir
functions:

```js
// :264  WINDOWS-aware — the one that crosses the boundary correctly
function helperStateDirWin() {
  const winTemp = process.env.TEMP;
  if (winTemp && /^[A-Za-z]:/.test(winTemp)) return `${winTemp}\\wwwrootsdx-helper`;
  return `${queryWindowsTemp()}\\wwwrootsdx-helper`;   // ask Windows via interop
}

// :278  POSIX — os.tmpdir()
function helperStateDir() {
  return path.join(os.tmpdir(), 'wwwrootsdx-helper');
}
```

Each has exactly ONE caller, and the split is the bug:

| caller | uses | gets (measured here) |
|---|---|---|
| `:523` WebView2 `userDataRoot` | `helperStateDirWin()` | `C:\Users\bazhou\AppData\Local\Temp\...` |
| `:489` `manifestPathFor` | `helperStateDir()` | `/tmp/wwwrootsdx-helper/...` |

Both values are consumed by **Windows** processes. One was translated; the
other was not. `manifestPathFor` builds the path that is written into
`HKCU\...\WEF\Developer` and handed to Excel — so Excel receives `/tmp/...`
and cannot open it.

Confirmed on this box: `os.tmpdir()` = `/tmp`, Windows `$env:TEMP` =
`C:\Users\bazhou\AppData\Local\Temp`. They never coincide under WSL. Also
confirmed `TEMP` is EMPTY in the WSL process, so the `/^[A-Za-z]:/` guard
correctly falls through to the interop query — `helperStateDirWin` works.

Repo-wide there is **no `wslpath` and no `wsl.localhost` anywhere**
(`rg` over `service/dist/src` + `bin`): path translation exists in exactly
one place, that regex, and only the webview path reaches it.

## Why it was introduced: the sibling was born solving a DIFFERENT bug

`git log -S helperStateDirWin` returns exactly one commit — `0427e7b`
(2026-09-11), titled **"THE PANE LOADS. Root cause fixed"**. Its subject is
not paths at all:

> a MACHINE-scope `WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS` pins every
> WebView2 on this box to `--remote-debugging-port=9223` and, fatally, does
> NOT include `--ignore-certificate-errors`. Office's shared profile
> inherits it, so the pane's webview REJECTED our per-session self-signed
> cert and the pane never loaded. **That is the Client connect timeout this
> phase chased for hours.**

The fix needed a **per-session WebView2 profile**, whose root must be a
Windows path — so `helperStateDirWin` was written *for the profile*, and
its header documents only profile concerns (elevation, silent fallback).
`manifestPathFor` predates it (`4d58282` and earlier) and was never
revisited, because nothing at the time said "every Windows-consumed path
needs this".

So the shape is: **a general rule was discovered while fixing a specific
symptom, and got applied only at the site that hurt.** The new function was
named `…Win`, which reads as "a Windows variant for Windows things" rather
than "the correct form for anything Windows will open" — so the untranslated
sibling kept looking legitimate.

:trap: **THE SAME SYMPTOM, TWICE, FROM DIFFERENT CAUSES.** `0427e7b` fixed
a `Client connect timeout` caused by cert rejection. The timeout we are
looking at now is byte-identical in the log and caused by an unreadable
manifest. The error text cannot distinguish them, so "we already fixed
this" is the wrong inference — and so is "the old fix regressed".

## Why nothing caught it

- **Both paths are "valid"** — `/tmp/wwwrootsdx-helper/1.<guid>.xml` is a
  real file that really exists on the Linux side. Every WSL-side assertion
  passes. Only the Windows consumer fails, and it fails by doing nothing.
- **The registry write SUCCEEDS.** `New-ItemProperty` stores a string; it
  does not validate that the string names a reachable file. So the
  register step reports success and `Test-Path` is never called.
- **`WEF\Developer` is per-user**, so even a manual check is easy to run
  against the wrong hive (see the sibling note's traps).

## The fix

One line, at `:489`: build the manifest path from the same Windows-aware
root the profile already uses. The path must be Windows-visible because
Excel opens it — the exact condition `helperStateDirWin` was written for.

Caveat worth keeping: the manifest must ALSO be written to a location the
WSL side can create. `helperStateDirWin` returns a Windows path, so the
writer needs the `/mnt/c/...` form to write and the `C:\...` form to
register — two spellings of one location. That is precisely the
translation pair `wslpath` provides, and it is why this is a small design
decision rather than a search-and-replace.

## Evidence
- Two state-dir functions, 14 lines apart, one caller each. [`service/dist/src/windows-helper/runtime-deps.js:264`, `:278`]
- The manifest path is built from the POSIX one. [`service/dist/src/windows-helper/runtime-deps.js:489`]
- The WebView2 profile is built from the Windows one. [`service/dist/src/windows-helper/runtime-deps.js:523`]
- `helperStateDirWin` entered in the pane-loads commit, for a cert bug. [`0427e7b`]
- No `wslpath` / `wsl.localhost` anywhere in `service/dist/src` or `bin`. [`rg` over both trees, 0 hits]
- `os.tmpdir()`=`/tmp`; Windows `$env:TEMP`=`C:\Users\bazhou\AppData\Local\Temp`. [measured on c02]
