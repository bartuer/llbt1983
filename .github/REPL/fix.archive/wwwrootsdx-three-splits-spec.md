# Spec for wwwrootsdx: three splits that must be fixed together

Filed 2026-09-14 from `research/cluster`, measured on c02 (a Dev Box:
WSL2 Ubuntu + Windows host, ssh-driven, no domain join).

## The symptom

`start_session` never returns. The service logs

```
[service] session 1 pane listening on https://127.0.0.1:58320
[service] session pane port=58320 excel pid=31512 (interop pid 1608630)
```

…and then waits forever for a pane that never connects. Excel IS running,
the pane IS served (HTTPS 200), 20 `msedgewebview2` processes are alive.

## The cause: the service and Excel are DIFFERENT WINDOWS USERS

On this host the service runs under WSL, reached over ssh, so its Windows
interop identity is the local account `nx`. Excel must run on the desktop,
which belongs to the domain account `FAREAST\bazhou`.

```
WSL interop identity   CPC-bazho-PMBMN\nx   S-1-5-21-2976049472-...-1002
desktop session owner  FAREAST\bazhou       S-1-12-1-1020811329-...
```

Three per-user resources are therefore written by one principal and read
by another. **Each one reports success to its writer.**

| # | layer | written | read | code |
|---|---|---|---|---|
| 1 | process/session | session 0 (no desktop) | desktop session 2 | `runtime-deps.js:539` |
| 2 | registry | `nx`'s `HKCU` | `bazhou`'s `HKCU` | `manifest.js:43,171-175` |
| 3 | manifest path | Linux `/tmp` | Windows `%TEMP%` | `runtime-deps.js:278` vs `:263` |

### 1. `spawn` lands Excel in session 0

`spawn(toExecutablePath(plan.command), plan.args)` from a WSL-side
service starts Excel in **session 0**, which has no desktop:

```
spawn("/mnt/c/.../EXCEL.EXE", ["/e"])  -> valid pid, NO error, NO exit
Get-Process EXCEL                      -> 1
SessionId                              -> 0
```

Worse than failing: a valid pid, no `error` event, and the process table
shows `EXCEL.EXE` running. Only the SessionId distinguishes it.

**Verified fix shape:** launch via a scheduled task with
`-LogonType Interactive` and `/RU <desktop owner>`. Measured working —
Excel appears in session 2. Registration needs admin (once, at
provisioning); **triggering works from WSL as `nx`** (`rc=0 SUCCESS`), so
the service needs no new privileges.

### 2. `HKCU` is a redirection, not a location

`manifest.js:43` registers the add-in at
`HKCU:\Software\Microsoft\Office\16.0\WEF\Developer`, written with a
literal `HKCU`. Measured:

```
WEF\Developer under nx      -> present   (the GUID)
WEF\Developer under bazhou  -> ABSENT
```

**Verified fix shape:** patched behind an env seam
(`process.env.WWWROOTSDX_WEF_KEY || <literal>`), pointed at
`HKEY_USERS\<desktop-sid>\...`, and the GUID landed where Excel reads it.
The SID is one `NTAccount.Translate` call.

:note: `verifyRegistration` uses the same constant, so a single change
covers both write and read-back.

### 3. the manifest path is built twice, for two filesystems

```
helperStateDir()     :278  path.join(os.tmpdir(), 'wwwrootsdx-helper')  -> /tmp/...      LINUX
helperStateDirWin()  :263  `${process.env.TEMP}\wwwrootsdx-helper`      -> C:\...\Temp\  WINDOWS
```

The first is where the XML is **written**; the second is what is
**registered** for Excel to open. On a normal Windows host these are the
same directory. Under WSL they are different filesystems and nothing
reconciles them. With `TEMP` overridden:

```
registry value -> C:\temp\wwwshared/wwwrootsdx-helper/1.a9a1d4f4-....xml
file on disk   -> none anywhere under C:\temp\wwwshared
```

Note the mixed separators — a Windows prefix through POSIX `path.join`.

## Workarounds that do NOT work (measured, so you needn't retry them)

| route | why it fails |
|---|---|
| override `TEMP` | moves the REGISTERED path, not the WRITTEN one |
| shared `C:\temp` dir | the file is still written to Linux `/tmp` |
| `\\wsl.localhost\<distro>` | **per-logon** share; `PathNotFound` as `bazhou` |
| a `.cmd` shim as `excel.exe` | Linux exec runs it through `/bin/sh` — needs a real PE |
| PE shim that self-registers | `exit=5` ACCESS_DENIED; `nx` cannot register for `bazhou` |

## Corroboration: the api-server has NEVER been connected to

Measured on c02 after 23h of api-server uptime, three independent ways:

```
docker logs | grep -c "client connected|new connection|conversation_create"
                                          -> 1   (a STARTUP registration line)
ss -tn state established | grep -c ":(6010|6011)"   (distro)    -> 0
same, inside the container                                      -> 0
L-server request corpus, non-probe requests                     -> 0
```

The WebSocket server is healthy and listening —

```
[I] Registered WebSocket handler for: conversation_create
[I] Registered WebSocket handler for: app_lifecycle
[I] WebSocket server is running on [URL]
```

— and **nothing has ever dialled it**. That is not a fourth defect; it is
the expected consequence of the three splits above. The pane is what
would open that WebSocket, and the pane never loads, so no client exists.

Two things this rules out for whoever picks up the fix:

- the api-server is not silently rejecting connections (there are none to
  reject);
- the LLM path downstream of it is healthy — a real completion from
  inside the container returns content, and L-server logs it.

:trap: `GET /health` returns `"wsConnections": false`, which reads like a
websocket FAULT. It is just a counter at zero. The honest check is
`ss -tn state established` on 6010/6011, which distinguishes "nobody
called" from "calls are failing".

:trap: `tmux capture-pane -t api-server` inside the container shows the
**dev-loop tsc watcher** (currently `Found 29 errors. Watching for file
changes.`), NOT the api-server. The api-server is started by the image
entrypoint as PID 1's child, so its stdout is a pipe into the CONTAINER
LOG — `docker logs officeagent-dev`. Reading the tmux pane and concluding
anything about the api-server is a category error.

**Those 29 errors were run down rather than waved away**, because
"unrelated" was an assumption. Measured:

```
error codes            65x TS2307 (cannot find module), 7x TS7006
affected projects      agents/excel-agent, agents/notebooks-cowork-agent,
                       modules/api, modules/orchestrator
@officeagent/rai       symlink -> modules/rai ... which has NO dist/
modules/api            also has NO dist/
the RUNNING api-server /app/api/src/app.js, dated Sep 13 10:21
```

So: no workspace package has been built, which is exactly why tsc cannot
resolve `@officeagent/*` declarations — and the api-server that is
actually serving :6010 comes from **`/app/api`, baked into the image**,
not from `/workspace/OfficeAgent`. The watcher's errors are real, they
are a source-tree build gap, and they do **not** affect the running
service.

That is worth knowing in both directions: H2's `STATE=HEALTHY` is not
lying, and a future "fix the TS errors" task must not expect the running
api-server to change as a result.

## What the fix needs

1. **One source for the manifest location**, under `/mnt/c/<shared>`,
   with the registered form derived by `wslpath -w` — never two
   independent expressions of "temp".
2. **The launching user's identity threaded through all three** —
   session, hive, and path. Fixing one in isolation moves the silent
   failure down a layer; that happened three times during this
   investigation.
3. **Keep the env seams.** `WWWROOTSDX_WEF_KEY` (and an equivalent for
   the helper dir) make this class of bug measurable without a rebuild,
   which is what allowed each layer to be isolated here.

## Cluster-side artifacts you can reuse

All in `research/cluster/bin/`, fleet-verified:

- `excel-session-bridge.sh` — registers the interactive task; `--run`
  proves it launches (PASS c01/c02, correct FAIL on boxes with no session)
- `excel-session-check.sh` — asserts the SessionId, never the count
- `excel-wef-hive.sh` — reproduces the hive finding in one command
- `llm-path-check.sh` — separates CAN-IT from HAS-IT on the LLM path
- `artifacts/ExcelShim.cs` — the PE trampoline, if a shim is ever wanted

:hard-rule: **assert the SessionId, never the process count.**
`Get-Process EXCEL` returning 1 is fully compatible with a completely
broken launch, and that is how this hid.
