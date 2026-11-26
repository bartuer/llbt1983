# The api-server's WebSocket is healthy; nothing is calling it

MEASURED 2026-09-14 on c02, container `officeagent-dev` (up 31 h).

## The question

Earlier I reported "no ws hit the api-server": 0 established connections,
0 client-connect log lines, `"wsConnections": false`. The open question was
whether the WS endpoint was BROKEN or merely UNUSED. Those need different
fixes, and the cheap probes cannot tell them apart.

Debugged on the box rather than collecting a trace bundle -- the service is
already running and reproducing locally would cost more than reading it.

## Answer: unused, not broken

A hand-rolled WebSocket handshake against the real endpoint:

```
GET /ws HTTP/1.1   Host: 127.0.0.1:6010
Upgrade: websocket  Connection: Upgrade
Sec-WebSocket-Key: <16 random bytes, base64>  Sec-WebSocket-Version: 13
-> HTTP/1.1 101 Switching Protocols
```

The server upgrades. The listener, the path, and the protocol are all fine.
`modules/api/src/app.ts:126`:

```ts
const wss = new WebSocket.Server({ server: externalServer, path: '/ws', ... });
```

So the remaining gap is a genuine absence of clients -- the add-in half of
the round trip (H4), which is blocked on the logon gate and the three
splits. No api-server bug to fix.

## The port map, measured

| port | role | handshake result |
|---|---|---|
| 5000 | published, nothing bound | `000` (no answer) |
| 6010 | **external API + `/ws`** | `/health` 200; `/ws` **101** |
| 6011 | internal API | 404 (routes, but not `/ws`) |
| 6020 | GHCP **debug-console** | 400 "WebSockets request was expected" |

Container listeners (`/proc/net/tcp6`, decoded): 22, 6010, 6011, 8080.

## Traps

1. **`400 "WebSockets request was expected"` on 6020 looks like the WS
   endpoint rejecting you.** It is a DIFFERENT server -- the GHCP
   debug-console (`ghcp-session-state.js:183`). I spent four probes
   handshaking against it, including a correct handshake that still got
   400, which nearly became "the WS server is broken". The agent's WS is
   on 6010. A 400 from the wrong port is not evidence about the right one.

2. **Testing `/` instead of `/ws` gives the same 400 as a broken server.**
   `WebSocket.Server({ path: '/ws' })` means every other path 400s by
   design. Read the server's own route before concluding it rejects you.

3. **`docker logs` is not proof of idleness, but `last_activity` is.**
   The Jupyter status line is the useful one:
   `{"connections": 0, "kernels": 0, "last_activity": "...T03:56:50.416Z",
   "started": "...T03:56:50.123Z"}` -- `last_activity` is 0.3 s after
   `started`, i.e. the kernel has done nothing since boot. An equality
   between those two fields is a much stronger idleness signal than an
   absence of log lines.

4. **`ss -lntp` is not installed in this container**; `docker exec ... ss`
   exits 1 with empty output, which reads like "no listeners". Decode
   `/proc/net/tcp` + `/proc/net/tcp6` (hex port in field 2) instead.
   Note the IPv4 table alone MISSES 6010/6011 here -- they bind v6.

5. **`wsConnections: false` stays false after a successful 101.** It is
   `wsManager.isConnected()` (`routes-external.ts:1261`), which reports a
   REGISTERED session in `connectedClientsMap`, not an open socket. A raw
   handshake never sends the session-init message, so the map stays empty.
   Do not use this field to test connectivity -- it answers a later
   question.
