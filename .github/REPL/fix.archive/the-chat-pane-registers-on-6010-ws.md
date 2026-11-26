# The chat pane IS the registered WebSocket client — `wsConnections` flips

MEASURED 2026-09-19 on c02, while a live `chatpane` session was open.

## The measurement

```
pane session OPEN   ->  /health {"wsConnections": true}
close_session       ->  /health {"wsConnections": false}
```

Causal, not correlational: the flag follows the session in both
directions. **Our task pane is the registered client** on
`ws://127.0.0.1:6010/ws`.

## Why that matters

`plan 16` G4 scoped itself honestly and said this leg could not be
asserted:

> NOT ASSERTED: add-in -> api-server(:6011). MEASURED 503
> `{"error":"No WebSocket client connected"}` — :6011 gates on REGISTERED
> clients (`wsManager.isConnected`), and a bare ws peer on
> `ws://localhost:6010/ws` opens but never registers.

That was true of a **bare ws peer**, which is what every headless probe
had. It is not true of the real pane: the pane connects, registers, and
`wsConnections` goes `true`. The gate that made `:6011` answer 503 is now
satisfied by the thing it was always waiting for.

## The chat path, as measured

```
pane (WebView2, Windows)  --ws://127.0.0.1:6010/ws-->  api-server (container)
                                                        -> lserver :11434  {"status":"ok"}
/health  {"status":"healthy","wsConnections":true,
          "externalPort":6010,"internalPort":6011,"error":null}
```

:trap: **THE CHAT IS A WEBSOCKET, NOT AN HTTP ENDPOINT.** I POSTed
`/v1/messages` to `:6011` expecting the 503 and got `http=000` — no
response at all. `:6011` is **not published to the host** (`ss -lnt |
grep -c 6011` = 0) and returns `000` even from inside the container. The
probe was wrong, not the service. Read `pane/oagent-chat.js`: the target
is `ws://127.0.0.1:6010/ws`.

:trap: **`localhost` FAILS WHERE `127.0.0.1` WORKS — AGAIN.** From the
Windows tier against the chat's own backend:

```
OK   http://127.0.0.1:6010/health -> 200
FAIL http://localhost:6010/health -> timed out
```

Same split as the pane listener (`manifest.js` records it for
`SourceLocation`): mirrored WSL networking resolves `localhost` to `::1`
first and IPv6 loopback is not forwarded. The chat code already uses the
working form — worth knowing before "fixing" it.

## What is NOT established

That a chat *message* round-trips to a model and returns an answer. The
transport is proven registered and the model backend is healthy
(`lserver :11434` → `{"status":"ok"}`), but no prompt was sent through
the chat surface in this measurement. Asserting the pane can reach the
model is not the same as asserting a reply, and the difference is exactly
the kind this project has been bitten by.
