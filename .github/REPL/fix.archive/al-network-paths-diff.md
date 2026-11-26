# Three ways into api-server :6010 — what each path proves, hop by hop

Written 2026-10-01 after plan 02 (al-smoke 23/23 PASS) and plan 49 M.4 L3
(c00_cli_fix, room `officeagent_merge` 20261001T081408Z-562d99).
Every row cites a measurement or a source line, not a guess.

## The one picture

```
              (A) Excel eval (eval/host)           (B) wserver L3             (C) al-smoke (plan 02)
Windows   Excel + Copilot pane (WebView2)          -                          -
            | flight Augloop.EndpointOverride:5
            v
WSL       AL :11040  <------------------------------------------------------  excel-agent-chat REPL
            | TokenServer :12000 (az-shim -> WAM)                              (test user, E2E_SERVICE_ENDPOINT)
            | workflow ExcelAgentExperimental                                 |
            v                                                                 v
          ws://127.0.0.1:6010/ws  <---  pane also dials :6010 directly   api-server-request.js -> :6010
            |                                                                 (session_init + conversation_create)
container api-server (officeagent-dev)  [:6011 internal, NOT published]
            | ANTHROPIC/OPENAI_BASE_URL
            v
WSL       L-server :11434  -> model (dev-gpt56-sol)
```

## Hop matrix

| hop                                | (A) Excel eval | (B) wserver L3                             | (C) al-smoke       |
|------------------------------------|:--------------:|:------------------------------------------:|:------------------:|
| Excel flights (EndpointOverride:5) | yes            | -                                          | -                  |
| CDP :9223 / pane DOM               | yes            | -                                          | -                  |
| AL :11040 + TokenServer :12000     | yes            | -                                          | yes                |
| AL workflow -> :6010 WS relay      | yes            | -                                          | yes                |
| :6010 session_init accepted        | yes            | yes                                        | yes                |
| chat turn reaches an LLM           | yes            | -                                          | yes                |
| container -> L-server :11434       | yes            | -                                          | yes                |
| wserver process in the path        | no             | **no** (scripts only live in its checkout) | no                 |
| asserts an ANSWER (not a 200)      | verdict        | no                                         | yes (`answer="4"`) |

So: (B) proves api-server is up; (C) proves everything (A) needs EXCEPT
Windows/Excel.  A failure in (A) that (C) passes is an Excel/pane/CDP
problem by construction (FRAGILITY.md F1-F16); a failure in (C) is a
WSL/AL/container/LLM problem and (A) cannot pass either.

## Why it feels over-complicated: four transports, two fallbacks

1. **HTTP->WS**: Excel talks AugLoop protocol to :11040; AL relays to the
   container over a WebSocket (`ws://127.0.0.1:6010/ws`).  The chat is a
   WS session, never an HTTP endpoint (fix.archive/the-chat-pane-registers-on-6010-ws.md).
2. **:6010 vs :6011**: :6010 is published, :6011 is the in-container
   internal proxy (`modules/api/src/app.ts:74`).  :6011 gates on a
   *registered* WS client, so a bare probe gets 503.
3. **The silent LLM fallback** (the plan-02 root cause): if
   `ANTHROPIC_BASE_URL`/`OPENAI_BASE_URL` are unset, provider-utils falls back
   to `localhost:6011` -> back through AL -> Substrate, which does not know
   L-server model names -> `400 Unknown model dev-gpt56-sol`.
   `boot-env-assert.ts:58` lists both shapes as legal, so it does not
   catch this.  Fixed: `container-up.sh --env-file bin/ctr-llm.env` (ffd5c43).
4. **Catchup relay**: catchup used to HTTP back to `localhost:11040`; now
   rides the existing AugLoop WS (`catchup-handler.ts:7`).  One more
   reason the container must keep its AL connection open.
5. **Loopback trap**: `localhost` -> `::1` under mirrored WSL, IPv6 not
   forwarded.  Use `127.0.0.1` from the Windows side.

## Auth chain (only (A) and (C) have one)

```
test user -> AL TokenServer :12000 -> KV cert (al-cert-kv-dev) via az
          az = bin/az-shim/az -> ado-token.mjs -> Windows node.exe (WAM)
```
Breaks seen in the fleet rollout: no `az` in WSL (shim), Windows node in
`C:\tools` (bd67c09), and an orphan TokenServer holding :12000 -> new one
SIGABRT -> "Server authentication did not complete in 30000 ms"
(cj00, fixed by the `alserver stop` :12000 sweep, e1bb312).

## Which check to run

| question                            | run                                                                        |
|-------------------------------------|----------------------------------------------------------------------------|
| is the container api up?            | `curl 127.0.0.1:6010/health` or (B) `api-server-up.sh`                     |
| does AL -> container -> LLM answer? | `/workspace/cluster/bin/al-smoke` (one line, ~20 s, names the failing hop) |
| does Excel reach all of the above?  | eval/host preflight (`bridge` step: `wsConnections==true`)                 |

Run them in that order: each one's scope contains the previous one's.

## Suggestion for plan 49 L3

Rename L3 to "api-server direct :6010", as c00_cli_fix proposed.  For an
AL hop without Excel, call `bin/al-smoke` rather than adding a wserver
proxy: it already covers (A)'s path minus Windows.

## Related
- fix.archive/alserver-build-setup-populate.md §8 (al-smoke hop table, traps)
- augloop-workflows .github/REPL/02.augloop.smoke.org.txt (measured hop table)
- OfficeAgent eval/host/README.md (bridge preflight), FRAGILITY.md
