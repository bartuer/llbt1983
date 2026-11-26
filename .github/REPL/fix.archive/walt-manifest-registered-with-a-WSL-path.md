# Why the Excel pane never loads: the manifest is registered with a **WSL path**

MEASURED 2026-09-18 on c02, plan 17 W1.1b. Four candidate causes were
eliminated by measurement before this one was found; the eliminations are
kept because each was believed at the time.

## The finding

`HKCU\Software\Microsoft\Office\16.0\WEF\Developer` — the key desktop
Excel reads for sideloaded add-ins — contains, in **bazhou's** hive:

```
5f44e06b-5263-441e-8b14-5c263774268d = /tmp/wwwrootsdx-helper/1.5f44e06b-....xml
```

That is a **Linux path**. Asked from Windows, through the same interop the
service uses:

```
Test-Path '/tmp/wwwrootsdx-helper/1.5f44e06b-....xml'   ->  False
```

Excel cannot open the manifest, so the add-in never appears, so the pane
never loads and never calls back — which surfaces exactly as the
uninformative `Client connect timeout` after 120 s. `session-manager.js`
predicts this failure in its own header: *"a pane that 404s or an add-in
that never appears — both of which surface as an uninformative connect
timeout."* This is the second branch.

The value must be a Windows path (`\\wsl.localhost\<distro>\tmp\...` or a
file copied to a Windows-visible location). A WSL path in that key is not
a permissions problem and not a trust problem; it is unreadable by the
process that consumes it.

## Four causes ruled OUT first — each by a measurement, not an argument

| candidate | how it was refuted |
|---|---|
| pane binds a loopback Windows can't reach | **200, 10469 bytes** from Windows against the LIVE listener |
| `localhost` vs `127.0.0.1` | upstream A/B in `manifest.js` (2026-09-11); reproduced here: `127.0.0.1` OK, `localhost` TIMED OUT |
| cert / TLS | `ephemeral-cert.js` puts BOTH names in the SAN |
| my hand-built fixture raised a repair dialog | rebuilt a **valid 9-part** workbook (styles/theme/docProps, all XML well-formed) — **same 120 s timeout** |

The last one matters most as a discipline point: the fixture theory was
plausible, the user proposed it, and it was still wrong. A 4-part xlsx IS
malformed and Excel WOULD prompt on it — but fixing that changed nothing,
which is the only reason we know it was not the cause.

## The identity confusion that made this hard to see

Two Windows users are in play, and they are NOT interchangeable:

```
ssh c02win          ->  CPC-bazho-PMBMN\nx    session 0   (service, no desktop)
WSL interop (bazhou) ->  FAREAST\bazhou        session 2   (the real desktop)
```

`HKCU` is per-user. Probing the Developer key over **ssh** reads `nx`'s
hive and answers `developer_key_exists=True` — a true statement about the
wrong user. The entry that matters lives in `FAREAST\bazhou`'s hive and is
only reachable by running PowerShell **through interop as bazhou**:

```bash
sudo -u bazhou /mnt/c/Windows/System32/WindowsPowerShell/v1.0/powershell.exe \
     -NoProfile -NonInteractive -File "$(wslpath -w script.ps1)"
```

:trap: **`Test-Path HKCU:...` OVER ssh ANSWERS FOR THE ssh USER.** It
returns True on a machine where the add-in is registered for somebody
else. There is no error and no hint that two hives exist.

:trap: **`-File` NEEDS A WINDOWS PATH.** Passing the Linux path to
powershell.exe fails; `wslpath -w` is required. The same class of mistake
as the bug being diagnosed — a Linux path handed to a Windows consumer.

:trap: **EXCEL COM CANNOT `SaveAs` IN SESSION 0.** `$wb.SaveAs()` raises
`Unable to get the SaveAs property of the Workbook class`. This is a
service-session restriction, not a bad argument, so "have Excel build the
fixture" is not available over the ssh tier.

## Correcting an earlier note in this archive

`walt-pane-127-is-correct-i-was-wrong.md` says an empty window list and
`excel=0` from session 0 prove nothing about session 2. The first half
stands. The second is **over-stated**: a later probe DID report `excel=1`
from session 0 while a session was live, so process COUNTS do cross the
boundary even though window enumeration does not. Corrected here rather
than edited there, so the sequence of belief stays legible.

## Status

Not fixed. The repair is in `wwwrootsdx` (`windows-helper/manifest.js`
writes the registry value), and the right form of the Windows path —
`\\wsl.localhost\...` UNC versus copying the manifest to a Windows temp
dir — is that repo's call: Excel has historically been unreliable reading
add-in manifests over UNC, so this is a real decision rather than a
one-word edit. Plan 17 owns the smoke, not the service.
