# `request-restart` silently drops :47390 — TCP is opt-in and the flag is not remembered

MEASURED 2026-09-19. Caused by me, on three boxes, before I noticed.

## The symptom

```
BOX  LSERVER  P11434  MCP   P47390  TOKEN
c01  23       ok      sock  off     mint
c02  23       ok      sock  off     mint
c03  23       ok      sock  LISTEN  mint
c04  42       ok      sock  off     mint
c05  23       ok      sock  LISTEN  mint
```

`wwwrootsdx-mcp status` reported **HEALTHY on 5/5** throughout. The MCP
unix socket was fine; only the TCP listener was missing — and the
container reaches the service through `host.docker.internal:47390`, so
`off` means the container tier cannot call it.

## The cause

TCP is **opt-in**, correctly:

```js
// tcp-port.js
if (raw === undefined || raw.trim() === '') return null;   // absent = OFF
```

and the launcher exports the variable only when asked:

```sh
# bin/wwwrootsdx-mcp
# TCP_PORT is empty unless `start --tcp` asked for it.
if [ -n "${TCP_PORT:-}" ]; then env ... WWWROOTSDX_MCP_TCP_PORT=... ; else env ... ; fi
```

`request-restart` re-runs the pane command **without** `--tcp`, so the
variable is gone and the service comes back correct-but-TCP-less.
Confirmed by reading the live process environment:

```
c01 UNSET      c02 UNSET      c04 UNSET
c03 WWWROOTSDX_MCP_TCP_PORT=47390      c05 ...=47390
```

The UNSET boxes are exactly the three I had restarted. Nothing else
correlates.

## The repair

`stop` then `start --tcp` — a bare `request-restart` will drop it again:

```
c01 P47390=LISTEN   c02 P47390=LISTEN   c04 P47390=LISTEN
```

## Traps

:trap: **`status` SAYS HEALTHY WITH THE TCP LISTENER MISSING.** It grades
the pane and the unix socket. A service can be HEALTHY and unreachable
from the container at the same time, and the only thing that separates
them is `ss -lnt | grep 47390`.

:trap: **A RESTART IS NOT A RE-START.** `request-restart` preserves the
pane, which is its whole point — but it re-derives the command from
defaults, so any flag passed at `start` time is silently lost. An
option-bearing service needs its options persisted, not re-typed.

:trap: **I CAUSED THIS AND READ IT AS A PRE-EXISTING REGRESSION.** Earlier
in the session I noted "3/5 FAIL on mcp=off" and moved on. The three
failing boxes were precisely the three I had restarted minutes before. A
red cell that appears right after your own action is a consequence until
proven otherwise.

## Not fixed upstream

The durable fix is for `request-restart` to persist the TCP flag (a state
file, or reading the current process's environment before respawning).
That is a `wwwrootsdx` change and is not made here — recorded so the next
restart does not silently re-open the hole.
