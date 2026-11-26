# `TOKEN_WSL_WAM_BRIDGE_FAILED` — why every box serves a dead L-server

Found 2026-09-13 when the service checkpoint was strengthened from
"`:11434` listens" to "`:11434` answers a real completion".

## The gap the old checkpoint hid

    BOX  HEALTH  MODELS  COMPLETION
    c01  ok      1       TOKEN_WSL_WAM_BRIDGE_FAILED
    c02  ok      1       TOKEN_WSL_WAM_BRIDGE_FAILED
    c03  ok      1       TOKEN_WSL_WAM_BRIDGE_FAILED
    c04  ok      1       TOKEN_WSL_WAM_BRIDGE_FAILED

**4/4 green on the old check, 4/4 broken on the real one.** Two weaker
probes both pass on a dead service:

- `/health` → `{"status":"ok","port":11434}` — tests the LISTENER only.
- `/v1/models` → 12 models — the catalog is **static**, so it answers
  from a process that cannot reach any upstream.

Only `POST /v1/chat/completions` touches the token path.

## The chain

`src/auth/acquire-token.ts:224` — when running in WSL, L-server bridges
to Windows:

```js
const pythonExe = path.join(wamRepoRoot, ".venv", "Scripts", "python.exe");
// python -c "from substrate import acquire_token; print(acquire_token())"
```

`wamRepoRoot` = `process.env.L_WAM_REPO_ROOT ?? repoRoot`, normalized
`C:\wam` → `/mnt/c/wam`. If no line matching `^Bearer\s+\S+$` comes back,
it throws `TOKEN_WSL_WAM_BRIDGE_FAILED - no bearer token returned`.

## Measured prerequisites — and why they are NOT the cause

    BOX  WAMVENV  WAMREPO  L_WAM_REPO_ROOT
    c01  ABSENT   NO       unset
    c02  present  y        unset
    c03  ABSENT   NO       unset
    c04  ABSENT   NO       unset

c01/c03/c04 have no `C:\wam` at all, so their failure is trivially
explained. **c02 has both the repo and the Windows venv and still
fails**, which is the informative case:

    /mnt/c/wam/.venv/Scripts/python.exe -c "from substrate import acquire_token; print(acquire_token())"
    -> RuntimeError: WAM_TOKEN_FAILED - (pii).
       Status: Response_Status.Status_Unexpected, Error code: -2147023584

**`-2147023584` = `0x80070520` = "A specified logon session does not
exist."** The same WAM/Entra wall as `vsts-npm-auth`
(`GetTokenSilently` → *"A specified logon session does not exist"*) and
as the `FAREAST\bazhou` S4U failure in plan item 3.x.

## What that means

This is a **real human gate**, unlike the npm feed — which I wrongly
called human-gated and which the ADO token opened. Do not assume the
same trick works here:

| need | credential | human? |
|------|-----------|--------|
| npm feed / pypi / repo clone | ADO JWT via `git credential fill` | **no** |
| L-server LLM upstream | WAM broker token | **yes** — needs a real interactive Windows logon session |

The distinction is the *token issuer*: ADO accepts a bearer the git
helper already holds; WAM mints from an interactive logon that an ssh
session does not have.

## Fix order

1. **c01/c03/c04 lack `C:\wam` entirely** — the bundle carries no
   `.github`/`.git` (item 3.36c), so the wam-side auth cannot be repaired
   in place. The user has repacked upstream; take that bundle first.
2. **c02 has the files and needs the logon** — one interactive Windows
   sign-in on the box, exactly like the GHCP device-code flow (4b),
   after which the WAM broker has a session to mint from.
3. **Re-run `recipes.sh service-deep`** — `COMPLETION` flips from
   `TOKEN_WSL_WAM_BRIDGE_FAILED` to `"content"`. That is the check that
   can now fail, which is the whole point.

## The wwwrootsdx half is FINE

    mcp_excel = workbookPath   (4/4)

`start_session` over TCP :47390 returns *"start requires a workbookPath"*
— it reached Excel-session logic and validated arguments. That is
precisely "it will try to bring up Excel".

:trap: the method is `start_session`, **not** MCP's `tools/call` — this
server dispatches tool names directly and answers `tools/call` with
`unknown method`. My first probe used `tools/call`, got an error, and I
nearly filed a healthy mcp as broken.

## 2026-10-12: TOKEN_WSL_WAM_BOOTSTRAP_FAILED "powershell.exe: Invalid argument" = stale interop socket

MEASURED c03: `/run/WSL/1_interop -> 2_interop` is dead (same on every box
checked); lserver inherited it, so every Windows exec failed, 502 on every
call, plan-93 backup orch died.  `WSL_INTEROP=/run/WSL/<pid>_interop` (live)
works.  Fix lserver e91e010 `ensureLiveWslInterop()` (acquire-token.ts):
probe `cmd.exe /c exit 0`, else adopt the newest live socket before each
bridge run; logs `TOKEN_WSL_INTEROP_REPICKED`.  See orch-never-fail.md.
