# walt W1.1 — the pane is REAL HEADFUL EXCEL, and three plan premises were wrong

MEASURED 2026-09-18 on c02 (the pilot) while executing plan 17 item W1.1.

The item asked for a "headless bridge client" that impersonates the Excel
pane over Socket.IO. **It cannot be written as specified**, and the reason
is not difficulty — it is that three of the item's stated premises do not
hold on the box. All three were checkable in under a minute.

## The three premises, each refuted by one command

| plan says | MEASURED | command |
|---|---|---|
| "the ALREADY-VENDORED socket.io client" | **no client exists** — only the *server* (`socket.io`) and raw `ws` | `ls node_modules/socket.io-client` -> ENOENT |
| dial the api-server's listener (`:6010`) | **no Socket.IO there** | `/socket.io/?EIO=4` -> `404 Cannot GET /socket.io/` |
| a session listener is up to dial | **none exists** — sessions are created on demand | container ports: `22 6010 6011 6020 8000 8080 8888`, none Socket.IO |

:trap: **`:6020` LOOKS LIKE THE ONE AND IS NOT.** It answers the
Socket.IO handshake path with **400** rather than 404, which reads as
"present but malformed request". The body settles it:

```
:6020  "WebSockets request was expected"      <- raw ws server
Socket.IO would say  {"code":0,"message":"Transport unknown"}
```

A 400/404 comparison alone would have picked the wrong port and produced
a connect timeout, which per the plan's own note "reads as a dead server".
**Read the body, not the status.**

## What the pane actually is

`:47390` is not HTTP at all — every route returned `000`, because it is an
**MCP JSON-RPC** socket. Asked properly (`tools/list` over the unix socket
`~/.local/state/wwwrootsdx/mcp.sock`) it names its own contract:

```
start_session   "Open an isolated desktop EXCEL session on the given
                 workbook and WAIT FOR ITS HEADFUL PANE TO CONNECT.
                 Returns a sessionId and the ownership record
                 (EXCEL PID, HTTPS port, add-in GUID, manifest path)."
execute_script  "Run Office.js in the session pane ..."
session_status · list_sessions · close_session · close_all_sessions
```

So the per-session HTTPS listener the pane transport binds to **does not
exist until `start_session` opens Excel**. There is no listener to dial
first; the order is inverted from what W1.1 assumes.

`EXCEL process count on the Windows tier: 0` — nothing has ever launched
it. That is the user's observation ("I have not seen wserver launch
excel"), confirmed at the process table.

## Why this is NOT a reason to write a fake pane

A client that impersonated the arm would satisfy `awaitPaneConnect` and
make the session report `ready` **with no Excel behind it** — which is
precisely the "plausible-fake" failure `pane-transport.d.ts` says the
original `notWired` stubs existed to avoid:

> A stub that returned success would report a session `ready` whose pane
> never connected.

It would also make W2's arithmetic meaningless: the add-up would be
answered by the model alone, never touching a workbook. Plan 17's own
`:WSERVER_IS_THE_OTHER_HALF_OF_THE_TRAJECTORY` is the point — W-Server
exists to record *whether the pane ever ran the script*. Faking the pane
deletes exactly the half the plan was written to add.

## The correct shape of W1.1

Drive the MCP verb, do not impersonate its client:

```
start_session {workbook}  ->  Excel opens, pane connects, sessionId
execute_script {sessionId, script}  ->  the add-up, in the workbook
close_session {sessionId}
```

This is strictly less code than a bridge client (no protocol to
transcribe, no sentinel to match, no vendored dep that is missing) and it
exercises the real chain. The `socket.io` SERVER is already vendored
because the service is the server; the arm is the client and ships in the
pane payload — which is why no client library is installed and why none
should be added.

## Standing trap this adds

**A dependency named in a plan is a claim, not a fact.** "already
vendored, so no npm install and no ADO token" was load-bearing for the
whole item and was false; the repo it cited has the *server* by the same
name. `ls node_modules/<exact-name>` before building on it.
