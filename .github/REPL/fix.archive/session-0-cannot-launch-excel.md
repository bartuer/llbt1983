# Session 0 has no desktop — why H4 stalled on a box with Excel installed

MEASURED 2026-09-14 on c01–c04.

H4 (the harness finish line: an Office.js add-in round trip) failed on c02
with every cheap probe green:

```
H4_MCP=LISTEN   H4_API=LISTEN
H4_RESULT=FAIL stage=start_session detail=<empty>

EXCEL.EXE                  79,162,608 bytes, present
Get-Process msedgewebview2 20
Get-Process EXCEL          0
service.log: "session 1 pane listening on https://127.0.0.1:58428"
```

mcp accepted the call and opened **its** half — a WebView2 pane — then
stalled forever on an Excel that never appeared.

## The missing fact was not "is Excel there" but "can it START here"

```
explorer.exe SessionId            = 2    <- the real desktop
an ssh-launched process SessionId = 0    <- services, NO desktop
query user -> bazhou  2  Disc            <- session 2 is LIVE, disconnected
```

Excel is a GUI application. **It cannot start in session 0.** Anything
driven over ssh — or from WSL, which is session-less — silently never
launches it. No error, no log line; the caller just waits.

:trap: **`Disc` is not `gone`.** c01/c02's sessions have been in state
`Disc` since 02:44 and launch Excel fine. A disconnected session is a
perfectly good target; an *absent* one is not.

## The fix was already in the house

`ee725aa "Run WAM auth in bazhou session"` solved exactly this shape for
the L-server token bridge, hours earlier and in a different subsystem:

```powershell
$principal = New-ScheduledTaskPrincipal `
    -UserId $InteractiveUser `
    -LogonType Interactive `
    -RunLevel Limited
```

(`L-server/src/auth/run-wam-bridge-in-session.ps1`)

That is what gives the child a real logon session. WAM needed it because
the broker wants an interactive logon (`0x80070520`, "no such logon
session"); Excel needs it because a GUI app wants a desktop. **Same
mechanism, two symptoms, one box.**

Proved with the same principal, `bin/excel-session-check.sh`:

```
EXCEL_COUNT=1  EXCEL_SESSION=2  DESKTOP_SESSION=2  CLEANED=0
RESULT=PASS excel launched in session 2
```

## It also settled a question we were about to answer wrongly

The installer's gate reports c01/c02 on `16.0.20501.20002` against a pin
of `20306.20002`, with `HEAL PATH: revert-to-devmain.ps1`. Reverting
would have been a ~6-minute **downgrade of a working Office** on four
boxes — and it would not have fixed anything, because the version was
never the problem. The installed build launches on demand.

The toolkit's hard rule is "never 20301" (a deterministic mso40 crash);
20501 and 20508 are *newer* than the pin, not older. Until H4 actually
fails on the installed build, the pin is a preference.

## And the script found real drift

```
BOX  query user                 excel-session-check
c01  bazhou  2  Disc            PASS (session 2)
c02  bazhou  2  Disc            PASS (session 2)
c03  No User exists for *       FAIL count=0
c04  No User exists for *       FAIL count=0
```

c03/c04 have **no interactive session at all**, so an
`-LogonType Interactive` task has nothing to attach to. They need a logon
established before H4 is meaningful there — a per-box human action of the
same family as the WAM gate (3.36d), which is now closed.

## CORRECTION 2026-09-14 — Excel DOES start in session 0. It is just useless there.

The title of this file is too strong, and the correction is the sharpest
finding in it. I wrote "session 0 cannot launch Excel" after
`cmd.exe /c "start notepad.exe"` produced nothing. Spawning Excel the way
the service actually does — `child_process.spawn` on the interop path —
tells a different story:

```
node spawn("/mnt/c/.../EXCEL.EXE", ["/e"])   -> pid=1431683, no error, no exit
Get-Process EXCEL (Windows tier)             -> 1
SessionId                                    -> 0          <-- !!
```

**Excel launches. It just launches into session 0, which has no desktop.**
So it sits there as a process that can never render a task pane and can
never be connected to — and the caller waits forever for a pane that
cannot exist.

That is strictly worse than a failure to start, because:

- `spawn` returns a **valid pid and emits no `error` event**, so every
  in-process check says success;
- the Windows process table shows `EXCEL.EXE` running, so an operator
  checking "is Excel up?" sees **yes**;
- only the SESSION ID distinguishes a working launch from a dead one.

:hard-rule: **when checking a GUI process on these boxes, assert the
SessionId, never the count.** `Get-Process EXCEL` returning 1 is
compatible with a completely broken launch. The `start notepad.exe`
no-op that first suggested "GUI cannot start" was a `cmd.exe /c start`
artifact, not the general rule — a direct spawn does start.

This also explains the log exactly: the service reaches
`session N pane listening on ...` (line 464) and never reaches
`session pane port=... excel pid=...` (line 560), because between them it
waits for the pane to connect back — and a session-0 Excel never will.

## The bridge works END TO END from WSL — measured, not inferred

The diagnosis above says "session 0 has no desktop". The actionable
question is whether WSL can reach session 2 *at all*, since that is where
wwwrootsdx runs. It can:

```
WSL: cmd.exe /c "echo hello-from-windows"     -> hello-from-windows   (console: WORKS)
WSL: cmd.exe /c "start notepad.exe"           -> 0 processes          (GUI: SILENT NO-OP)
WSL: schtasks.exe /Run /TN WwwrootsdxExcelLaunch
                                              -> SUCCESS
     Get-Process EXCEL (Windows tier)         -> 1
     SessionId                                -> 2
```

So **interop is healthy and the desktop is the only missing piece**. A
console process launched from WSL runs fine; a GUI process started the
same way never appears and reports no error. Routing the launch through
a pre-registered scheduled task with `-LogonType Interactive` bridges the
gap, triggered by nothing more exotic than `schtasks.exe /Run` from WSL.

That is the shape wwwrootsdx needs: it does not have to *become* an
interactive process, it only has to *trigger* one.

:trap: **`tasklist.exe` piped through WSL reported 0 while Excel was
running.** The Windows-tier `Get-Process EXCEL` said 1 and `SessionId`
said 2 at the same moment. A WSL-side process probe of Windows state is
not trustworthy here — ask Windows, on the Windows tier.

:trap: **four "session 1 pane listening on ..." lines, four different
ports, all dead.** Each failed `start_session` opens a WebView2 pane,
waits for an Excel that never comes, times out and tears the listener
down — and the session counter never advances past 1. A log full of
"listening" lines therefore reads like four successes and is four
identical failures.

## Why a .cmd shim does NOT work from a WSL-side service

The obvious fix — point `WWWROOTSDX_EXCEL_PATH` at a wrapper that
re-launches Excel through an interactive scheduled task — is blocked by a
layer below the one you are reasoning about.

The shim works perfectly **when Windows runs it**:

```
c02win: cmd.exe /c "C:\temp\excelshim\excel-shim.cmd" /x "C:\temp\h4.xlsx"
        Get-Process EXCEL -> 1   SessionId -> 2      <- PASS
```

and fails when **node on the WSL side** spawns the same file:

```
spawn("/mnt/c/temp/excelshim/excel.exe", ["/x", wb])
  -> exit=2
  -> /mnt/c/temp/excelshim/excel.exe: 1: @echo: not found
     /mnt/c/temp/excelshim/excel.exe: 2: setlocal: not found
     Syntax error: end of file unexpected
```

**Linux exec ran the batch file through `/bin/sh`.** A file under
`/mnt/c` with the exec bit set is an executable *to Linux*, so
`spawn(path)` hands it to the ELF loader, which falls back to `sh` — it
never reaches Windows at all. WSL interop only kicks in for a real PE.

Renaming it `excel.exe` does not help: `file` still reports
`DOS batch file, ASCII text`, and the name is what
`validateOverride` checks, not the content.

So the override route needs a genuine **PE** trampoline, not a script.
Options, cheapest first:

1. teach wwwrootsdx to launch through the interactive task directly
   (the change belongs there, and `run-wam-bridge-in-session.ps1` is the
   reference);
2. ship a tiny compiled `excel.exe` forwarder;
3. have the service spawn `cmd.exe /c <shim>` rather than `<shim>`.

:trap: **exit=2 from a WSL spawn of a Windows batch file is a SHELL
error, not the program's exit code.** It reads like "the shim failed"
and means "the shim was never run as a program". Capture stderr before
concluding anything about a cross-boundary spawn.

:trap: **`schtasks /Create` without `/RU` registers the task as the
INVOKING user.** Measured: `Principal.UserId` came back as `nx` (the ssh
account) rather than `bazhou` who owns session 2, so `/IT` had no session
to attach to, `LastTaskResult` was 267011, and Excel never appeared —
while `schtasks /Run` still reported SUCCESS.

## The PE trampoline works — and then hits an IDENTITY wall

Replacing the `.cmd` with a real PE (5 KB C#, compiled on the box with
the in-box `csc.exe`) crosses the exec boundary cleanly:

```
file excel.exe                 -> PE32 executable for MS Windows
spawn(excel.exe, ["/x", wb])   -> runs as a WINDOWS process (no /bin/sh)
```

It then fails on something no amount of shimming fixes:

```
exit=5                                  <- ERROR_ACCESS_DENIED
interop_user = cpc-bazho-pmbmn\nx       <- who WSL interop runs as
session 2    = FAREAST\bazhou           <- who owns the desktop
```

**`nx` cannot register a scheduled task that runs as `bazhou`.** They are
different principals — one local, one domain — so the trampoline is
denied at the point it tries to cross into the desktop user's session.

That is why the earlier `excel-session-bridge.sh` worked: it registers
the task over **ssh to the Windows tier**, where the caller is already
an administrator, and only *triggers* it from WSL. Registration and
triggering have different privilege requirements, and only triggering is
reachable from the service.

So the shape that can work, without touching wwwrootsdx, is:

1. **pre-register** the task once per box (admin, over the Windows tier) —
   `excel-session-bridge.sh` already does this;
2. have the shim only **`schtasks /Run`** it — no `/Create`, no `/RU`,
   nothing that needs to name another principal.

The cost is that a pre-registered task carries FIXED arguments, while
`buildLaunchPlan` passes a per-session workbook. Bridging that needs the
argument to travel out-of-band (a file the task reads), which is real
work and belongs upstream in wwwrootsdx rather than in a shim.

:trap: **exit=5 from a spawned Windows process is ERROR_ACCESS_DENIED,
not a program failure.** Like the earlier `exit=2` (which was `/bin/sh`
refusing a batch file), the number describes the BOUNDARY, not the
logic.

## Where the shim attempt stopped, and why it should stop there

Four boundaries were crossed, each measured, each real:

| boundary | symptom | fix |
|---|---|---|
| exec | `exit=2`, `@echo: not found` | a real PE, not a `.cmd` |
| identity | `exit=5` ACCESS_DENIED | pre-register as admin; shim only `/Run` |
| naming | `exit=1`, trigger of a task that did not exist | one task name, shared |
| argument passing | `LastTaskResult=1`, `set /p` read empty | trailing CRLF in the arg file |

After all four, `schtasks /Run` reports SUCCESS, the arg file reads back
correctly (`GOT="C:\Program Files\...\EXCEL.EXE" "/x" "C:\temp\h4.xlsx"`),
and Excel still does not appear — `LastTaskResult=1`.

**That is the signal to stop.** Every remaining suspect is inside `cmd`'s
quoting of a re-read command line, and each probe costs a compile + a
task round trip. The shim has become a second implementation of
wwwrootsdx's launcher, maintained blind, to avoid a one-line change in
the code that owns the spawn.

:hard-rule: **when a workaround needs four boundary crossings, the fix
belongs upstream.** `runtime-deps.js:539` is a single `spawn`; routing it
through the interactive task there has none of these problems, because
the service already knows the workbook, already runs as the right user
for `/Run`, and never needs to serialise argv through a file.

What this work DID establish, and what upstream can rely on:

- the task approach is sound — `excel-session-bridge.sh --run` launches
  Excel in session 2, measured PASS on c01 and c02;
- pre-registration must happen as an admin on the Windows tier, but
  **triggering works from WSL as `nx`** (`rc=0 SUCCESS`), so the service
  needs no new privileges;
- `c03/c04` have no interactive session at all and must get one before
  any of this is meaningful there.

## RESOLVED: the service now launches Excel into session 2

The shim chain works end to end. The final two defects were both `cmd`
quoting, and both were invisible — `schtasks /Run` reported SUCCESS
throughout:

**1. The registered task argument carried LITERAL `\"`.** A bash-heredoc
escape leaked into the task:

```
ARGS=/c \"C:\temp\excelshim\excel-launch.cmd\" C:\temp\excelshim\args.txt
```

`cmd.exe` cannot parse that, so **the task body never ran at all** — an
instrumented `launch.log` stayed EMPTY while `LastTaskResult` was 1.
These paths have no spaces, so the quotes bought nothing and cost the
whole feature.

**2. `cmd /c %LAUNCH%` strips the outer quotes.**

```
'C:\Program' is not recognized as an internal or external command
```

The cure is an extra surrounding pair — `cmd /c "%LAUNCH%"` — because
`cmd` removes one layer and the real quotes survive. (`start ""` has the
same class of defect for a different reason: it eats the first quoted
token as a window TITLE.)

With both fixed, the service reaches line 560 for the first time:

```
[service] session 1 pane listening on https://127.0.0.1:58320
[service] session pane port=58320 excel pid=31512 (interop pid 1608630)
Get-Process EXCEL -> 1   SessionId -> 2
```

Note `excel pid=31512 (interop pid 1608630)` — the service correctly
resolves the real Windows pid, which it needs for cleanup.

### What is still open: the add-in does not load

H4 still fails at `start_session`, but one layer further in. Measured
after a clean restart:

```
pane HTTPS                 -> 200
msedgewebview2 processes   -> 20
EXCEL                      -> 1, session 2
start_session              -> times out, no reply
```

So Excel runs on the desktop, the pane is served, and the webview is
alive — but Excel never loads the manifest into a task pane that connects
back. That is add-in registration/sideload territory (`manifest.js`,
the per-session GUID, the trust store), NOT session plumbing.

:trap: **`session 1 already exists`** — a failed `start_session` leaves
the session registered, and the counter never advances past 1, so the
NEXT attempt fails with a different and more confusing error.
`close_all_sessions` is advertised in `tools/list` but returns
`unknown method`, so the only reliable reset is restarting mcp.

## ROOT CAUSE of the add-in failure: TWO HKCU HIVES

The manifest is registered under `HKCU:\Software\Microsoft\Office\16.0\
WEF\Developer` (`manifest.js:43`). **`HKCU` means "the hive of whoever is
running"** — and after the session fix, that is two different people:

```
registration runs as   nx      S-1-5-21-2976049472-...-1002   (local)
Excel runs as          bazhou  S-1-12-1-1020811329-...        (AzureAD)

HKCU\...\WEF\Developer  under nx      -> present
HKCU\...\WEF\Developer  under bazhou  -> ABSENT
```

So the service faithfully registers the add-in **into a hive Excel never
reads**. Every visible symptom is explained: the pane serves HTTPS 200,
20 webview processes run, Excel is alive in session 2 — and no task pane
ever appears, because Excel looked for the manifest in its own HKCU and
found nothing.

:hard-rule: **`HKCU` IS NOT A LOCATION, IT IS A REDIRECTION.** Any
registration a WSL-side service performs for a process that will run as a
DIFFERENT Windows user must target `HKEY_USERS\<SID>` explicitly, never
`HKCU`. The bug is invisible locally — `Test-Path HKCU:\...` returns
`present` to the writer — and only shows up as "the other process ignores
it".

This is the same family as the session-0 finding one level up: the launch
succeeded into the wrong *session*, and the registration succeeded into
the wrong *hive*. Both report success to the caller.

### The fix, and where it belongs

The clean fix is upstream: `manifest.js` should write to
`HKEY_USERS\<sid-of-the-launching-user>` when the Excel it is preparing
for runs as someone else. The SID is already derivable — the shim knows
the target user, and `NTAccount.Translate` resolves it in one call.

A cluster-side workaround is possible (mirror the key into bazhou's hive
after registration) but it would race the service's own cleanup, which
deletes the manifest per session. That is the point at which a workaround
stops being cheaper than the real fix.

## The hive fix was TESTED, and it is necessary but not sufficient

Rather than assert the upstream fix, it was measured. `manifest.js` was
patched ON THE BOX to make the key path overridable
(`process.env.WWWROOTSDX_WEF_KEY || <the literal HKCU>`), mcp restarted
pointing at bazhou's hive, and H4 re-run:

```
WWWROOTSDX_WEF_KEY=Registry::HKEY_USERS\S-1-12-1-1020811329-...\Software\...\WEF\Developer

HKEY_USERS\<bazhou>\...\WEF\Developer
  VALUES=70fb6562-552a-4561-975a-b49848b6a513     <- the manifest GUID, in the RIGHT hive
Get-Process EXCEL -> 1
[service] session pane port=57074 excel pid=22300 (interop pid 1641644)
```

So the diagnosis is confirmed — with the override, the GUID lands where
Excel can see it, which it never did before. **The registration half is
solved by that one change.**

H4 still times out at `start_session`, so something further remains in
the pane handshake. What that rules IN, for whoever picks this up:

- the SID resolution works and the key path is the only thing wrong in
  `manifest.js`;
- a single env-var seam (`WWWROOTSDX_WEF_KEY`) is enough to make the fix
  testable without a rebuild — worth keeping upstream even after the
  real fix, because it makes this class of bug measurable;
- the manifest FILE is deleted when `start_session` fails, so a
  post-mortem cannot inspect it. Instrumenting that cleanup is probably
  the next cheapest step.

:trap: the patched `manifest.js` was RESTORED from backup afterwards —
`grep -c WWWROOTSDX_WEF_KEY` returns 0 on the box. A dist file edited in
place to test a hypothesis is a trap for the next reader, who has no way
to know it is not upstream's code.

## The SAME split, a third time: the manifest FILE is unreachable too

Chasing "why does the pane never connect" led to the same two-user
problem at a third layer. `runtime-deps.js:489` writes the manifest to
`helperStateDir()`, which is the **Windows user's TEMP**, resolved via
interop:

```
interop $env:TEMP        -> C:\Users\nx\AppData\Local\Temp
helper dir               -> C:\Users\nx\AppData\Local\Temp\wwwrootsdx-helper

ACL on C:\Users\nx\AppData\Local\Temp:
  NT AUTHORITY\SYSTEM
  BUILTIN\Administrators
  CPC-bazho-PMBMN\nx          <- and nobody else
```

**`FAREAST\bazhou` is not on that ACL.** So even with the hive fix
pointing Excel at the right registry key, the key's VALUE is a path into
a directory Excel cannot read. The manifest would be invisible to it.

That is three layers of one root cause, each of which reports success:

| layer | writes as | reads as | symptom |
|---|---|---|---|
| process launch | `nx` (session 0) | — | Excel starts, no desktop |
| registry | `nx`'s HKCU | `bazhou`'s HKCU | GUID invisible |
| manifest file | `nx`'s TEMP | `bazhou` | path unreadable |

The code is not wrong in isolation — `HKCU` and `$env:TEMP` are the
correct idioms for a process serving ITSELF. They are all wrong the
moment the service launches Excel as a DIFFERENT user, which is exactly
what the session-0 fix required.

:hard-rule: **a service that launches a GUI app as another user must
treat EVERY per-user path as that user's, not its own** — session,
`HKCU`, and `%TEMP%` at minimum. Fixing one and not the others just moves
the silent failure one layer down, which is what happened here twice.

### What this means for the upstream fix

The hive change alone is **not sufficient**, and now it is clear why. The
real fix needs the launching user's identity threaded through all three:
run in their session, write their hive, and stage the manifest somewhere
they can read (a shared location, or their own TEMP resolved by SID).

`%TEMP%` was never observed empty-but-present here — the helper dir does
not exist at all (`ABSENT`), because every session so far failed before
creating it. That is worth knowing before someone reads its absence as a
separate bug.

## The manifest path has TWO HALVES, and they point at different filesystems

Overriding `TEMP` to a shared Windows dir got further and exposed the
real shape. The manifest path is built TWICE, by two different functions:

```
helperStateDir()      (runtime-deps.js:278)  -> path.join(os.tmpdir(), 'wwwrootsdx-helper')
                                                = /tmp/wwwrootsdx-helper        [LINUX]
helperStateDirWin()   (runtime-deps.js:263)  -> `${process.env.TEMP}\wwwrootsdx-helper`
                                                = C:\...\Temp\wwwrootsdx-helper [WINDOWS]
```

The first is where the XML is **written**; the second is what gets
**registered** so Excel can find it. On a normal Windows host they are
the same directory. Under WSL they are **different filesystems**, and
nothing reconciles them.

Measured with `TEMP=C:\temp\wwwshared`:

```
registry value -> C:\temp\wwwshared/wwwrootsdx-helper/1.a9a1d4f4-....xml
file on disk   -> none anywhere under C:\temp\wwwshared
```

Note the **mixed separators** in the registered value — a Windows prefix
joined with POSIX `path.join`. That alone would make it unopenable even
if the file existed.

So `TEMP` is not a usable seam: moving it changes the REGISTERED path
without moving the WRITTEN one. The two must be derived from a single
source and translated with `wslpath`, which is upstream work.

### The full shape of the bug, finally

| layer | written where | read where | reconciled? |
|---|---|---|---|
| process | session 0 (`nx`) | desktop (`bazhou`) | no |
| registry | `nx`'s HKCU | `bazhou`'s HKCU | no |
| manifest path | Linux `/tmp` | Windows `%TEMP%` | no |

Three independent splits, all created by the same assumption — that the
writer and the reader are the same user on the same filesystem — and all
three must be fixed together. Fixing any one of them in isolation moves
the silent failure down a layer, which is what happened three times
here.

## The WSL UNC route is closed too — `\\wsl.localhost` is PER-USER

The obvious reconciliation for the path split is to register the Linux
file's UNC form instead of a `C:` path, since `wslpath -w /tmp` returns
one:

```
wslpath -w /tmp  ->  \\wsl.localhost\Ubuntu\tmp
```

It does not work, and the reason is the same two-user split one more
time. Reading that path **as the desktop user**, via an interactive
scheduled task:

```
WHOAMI=FAREAST\bazhou
UNC=PathNotFound
```

`\\wsl.localhost` is materialised per Windows logon session by the WSL
service for the user who started the distro. `bazhou` never started it —
`nx` did, over ssh — so the share simply does not exist in bazhou's
namespace. Excel, running as bazhou, cannot open a `\\wsl.localhost`
path any more than it can read `nx`'s `%TEMP%`.

That closes the last cheap workaround:

| route | why it fails |
|---|---|
| `TEMP` override | moves the REGISTERED path, not the WRITTEN one |
| shared `C:\temp` dir | the file is still written to Linux `/tmp` |
| `\\wsl.localhost` UNC | per-user share; invisible to the desktop user |

:hard-rule: **`\\wsl.localhost\<distro>` is not a machine-wide path.**
It is a per-logon projection, so it cannot be used to hand a file from a
WSL-side service to a Windows process running as a different user. Only
a real filesystem location both principals can reach — a `C:` path
written through `/mnt/c` — satisfies that.

### The one-line shape of the upstream fix

Everything measured points at the same minimal change: write the manifest
under `/mnt/c/<somewhere shared>` and register the `C:`-form of that same
location, derived once and translated with `wslpath`. That fixes the path
split; the session and hive splits still need the launching user's
identity threaded through, as recorded above.

## The pattern this belongs to

Four times in one session, a green check hid a dead layer:

| the check that passed | what was actually dead |
|---|---|
| `:11434` LISTEN | the pane was empty |
| dev-loop pane exists | it held crash output |
| `/health` ok, `/v1/models` ok | every completion failed |
| Excel installed, pane listening | Excel could not start |

Each time the fix was to assert the *next* layer down. H4 exists to be
the last one for the harness: a value written to a cell and read back,
not a status.

:hard-rule: **the pane is not the app.** mcp will happily bring up a
WebView2 pane on a box where Excel cannot run, and that pane listening on
`https://127.0.0.1:58428` looks exactly like success.
