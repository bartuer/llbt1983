# RETRACTION — `127.0.0.1` is the CORRECT pane host, and upstream already proved it

MEASURED 2026-09-18 on c02. This file replaces
`walt-pane-binds-loopback-excel-cannot-reach-it.md`, which was **wrong**
and is deleted. Recording the error because the reasoning that produced it
is a repeatable trap, not a one-off slip.

## What I claimed, and why it was wrong

I claimed `pane-server.js:152` (`opts.host ?? '127.0.0.1'`) binds a
loopback Excel cannot reach, and cited a Windows-tier probe returning
`Unable to connect to the remote server`.

`windows-helper/manifest.js` had **already measured the opposite**, in a
header comment dated 2026-09-11, against the same live listener:

```
https://localhost:<port>/index.html    TIMED OUT
https://127.0.0.1:<port>/index.html    200, 10361 bytes
```

The manifest said `localhost` until that date, and that was the cause of a
`Client connect timeout` — the exact symptom I was chasing. **The fix was
to move TO `127.0.0.1`, which is what the code now does.**

Cause, confirmed independently here: `networkingMode=mirrored` is set in
`/mnt/c/Users/{bazhou,nx}/.wslconfig` on this box. Windows resolves
`localhost` to `::1` first, and IPv6 loopback is not forwarded into WSL —
IPv4 is. So `127.0.0.1` is the reachable name and `localhost` is not.

The certificate is not the gate either: `ephemeral-cert.js` puts BOTH
names in the SAN deliberately, so either host can be served.

## Why my probe "confirmed" a false story

My Windows probe hit `https://127.0.0.1:43935/` and failed — but by the
time it ran, **the listener was already gone**. The service log's last
line is the listener coming up; there is no connect-timeout and no error
after it, because my `start_session` call was killed when its ssh was
backgrounded mid-handshake. I probed a dead port and read the failure as
a routing fact.

:trap: **A FAILED PROBE AGAINST A DEAD LISTENER IS INDISTINGUISHABLE FROM
A ROUTING FAILURE.** Both are "connection refused / unable to connect".
The control that separates them is asking whether the listener is STILL
BOUND at probe time (`ss -lnt | grep <port>` in the same minute) — which I
did not do. I ran it later, saw nothing, and misread that as teardown
after a failure rather than as the reason the probe failed.

:trap: **I DERIVED A CAUSE FROM SOURCE AND NEVER READ THE HEADER ABOVE
IT.** `pane-server.js:152` is 1 line; the answer was ~30 lines away in a
sibling file, written as a dated A/B with byte counts. `prg`'s own rule —
the header comment IS the tool description — applies to reading code, not
just to writing tools. Grep found the constant; I stopped before reading
what the codebase said ABOUT the constant.

## What is actually unresolved

Not the bind. The open question is why the pane did not load in the run
the user observed, and the log cannot answer it because the session was
killed before it reached a verdict. The next step is a clean
`start_session` that is allowed to finish, with the listener probed from
Windows **while it is still up**.

Also still true and unaffected by this retraction:

- `start_session`'s tool schema says `workbook`; the handler requires
  `workbookPath`. A caller obeying `tools/list` is rejected. That is a
  real upstream defect, independent of any of the above.
- The `socket.io-client` dependency plan 17 W1.1 assumed is absent; only
  the server is vendored. Unchanged.

## The standing lesson

**Upstream measured it first. Look for that before measuring it again** —
and especially before contradicting it. A dated A/B in a header outranks a
fresh probe whose preconditions were never checked.

---

# THE REAL VERDICT — session 0 has no desktop, and the pane needs one

The `start_session` call finally returned (it had NOT been killed — my
retraction above was wrong about that too; it ran the full timeout):

```
session 1 failed to start: pane for session 1 did not connect within
120000 ms (Client connect timeout: the pane never called back --
classify a blocking Windows trust/add-in dialog before treating this
as capacity)
```

The error names its own next step, so I classified it. Measured on the
Windows tier:

```
whoami      = CPC-bazho-PMBMN\nx
session_id  = 0                      <- non-interactive service session
quser       = bazhou  rdp-sxs26073...  ID 2  Active
```

**Two different Windows sessions, and only one has a desktop.**

| who | session | desktop | sees the pane / a dialog |
|---|---|---|---|
| `nx` (our ssh tier) | **0** | none | no |
| `bazhou` (RDP, logged on since 9/14) | **2** | yes | **yes** |

The wwwrootsdx service runs as Linux user `bazhou` and spawns Excel via
WSL interop, so Excel lands in **bazhou's interactive session 2** — which
is exactly where the user saw it. The webview that must call back, and any
trust/add-in dialog gating it, are both in session 2.

So the pane did not fail to *route*; it plausibly never got past a
**modal in a desktop our automation cannot observe or click**. My earlier
Windows probes returned "no windows, excel=0" not because nothing was
there, but because **session 0 cannot enumerate session 2's windows.**

:trap: **AN EMPTY WINDOW LIST FROM SESSION 0 IS NOT EVIDENCE OF NO
DIALOG.** `Get-Process | where MainWindowTitle -ne ''` returns nothing
across a session boundary. Read as "no dialog present", it retires the
one hypothesis the error message explicitly asked you to classify. This
is the same shape as the `-t win` trap already in this archive: the probe
answered from the wrong context and looked clean doing it.

:trap: **`excel=0` FROM SESSION 0 IS ALSO CROSS-SESSION.** It agreed with
a later teardown and so looked corroborated, but a session-0 process
count is not authoritative about session 2 either.

## What this means for plan 17

The blocker is not a bind, a cert, or a protocol. It is that a headless
smoke needs the pane to connect **without a human in session 2 to dismiss
a dialog**. Options, none free:

- run the smoke AS the interactive session (drive from bazhou's session 2)
- pre-trust the add-in so no dialog can appear (registry/Trust Center)
- prove no dialog is involved by enumerating windows FROM session 2

The last one is the cheapest and must come first — everything above
assumes a dialog that has not yet been observed, precisely the assumption
this file exists to stop making twice.
