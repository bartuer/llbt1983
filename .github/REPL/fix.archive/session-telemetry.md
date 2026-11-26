# session telemetry — column -> source map (plan 35 Phase 1)

MEASURED 2026-09-26 on **cj07** (`CPC-bazho-WAW7X`), WSL tier, copilot
1.0.88.  Every row below was read on the box, not inferred.

> **What this map does NOT carry: cost.** For how long each source takes
> to query, and the `immutable=1` flag that makes the live sqlite store
> read a day stale, see
> [`session-query-cost-and-the-wal-trap.md`](session-query-cost-and-the-wal-trap.md).
> This map is also silent on `~/.copilot/session-store.db`, which is the
> cheapest source of all (1.3 ms) and carries the in-flight turn.

## Service name -> port (35 1.1, closes the 33 :NOTE)

| name    | port             | process                                   | probe |
|---------|------------------|-------------------------------------------|-------|
| lserver | 0.0.0.0:11434    | node tsx `/workspace/lserver/L-server`    | `/health` -> `{"status":"ok","port":11434}` |
| tserver | 0.0.0.0:11435    | `/opt/fleet-token/bin/fleet-token-server.mjs` | `/health` -> `{"status":"ok","port":11435}` |
| wserver | 127.0.0.1:47390  | `/workspace/wwwrootsdx/service/dist/src/service-main.js` | loopback only |
| aserver | 0.0.0.0:6010     | docker-proxy -> `officeagent-dev` api-server | `/health` -> `{"status":"healthy",...}` |
| (ws)    | 0.0.0.0:6020     | same container                            | `400 WebSockets request was expected` |

"aserver" = the container api-server on **:6010** — confirmed.

## Column -> source

| column          | source | notes |
|-----------------|--------|-------|
| uuid, started, model, cwd, head0 | `events.jsonl` line 1 `session.start`: `.data.sessionId/.startTime/.selectedModel/.context.cwd/.context.headCommit` | |
| name            | `workspace.yaml` `name:` | |
| live            | `inuse.<pid>.lock` + `/proc/<pid>/cmdline ~ copilot` | as `recipes.sh ghcp` |
| state           | last event type (ghcp) **+ HITL override below** | |
| turns           | count `assistant.turn_end` | |
| tokens_in/out, requests | lserver `L_PROMPT_DIR` (`/workspace/L-server`) `*.json` system prompt `session-state/<uuid>` JOIN sibling `*.response.json` `.output.tokenUsage` | see attribution |
| lserver errors  | `*.response.json` `success:false` (per session, via same join) + `server.jsonl` `level:"ERROR"` (per box: token/WAM failures carry no requestId) | |
| commits         | `git -C <cwd> rev-list --count <head0>..HEAD` | per-REPO, not per-session (below) |
| diffstat        | `git -C <cwd> diff --shortstat <head0>` | same caveat |
| hitl            | events.jsonl, see below | |

### NOT sources (measured zero)
- CLI `session.shutdown.modelMetrics.*.usage.*Tokens` = **0** and
  `totalNanoAiu` = 0 under a BYOK provider (`COPILOT_PROVIDER_TYPE=openai`,
  base `http://127.0.0.1:11434/v1`).  `requests.count` IS real (43).
- `codeChanges` in `session.shutdown` exists only after exit — no use for a live row.

## Token attribution — DECISION: option (c), prompt fingerprint

The CLI system prompt carries
`<session_context>\nSession folder: /root/.copilot/session-state/<uuid>`,
and lserver logs the full request body (`*.json`) beside its usage
(`*.response.json`).  Regex `session-state/([0-9a-f-]{36})` on `.system`.

- **:test_tool: 2 slots busy at once** — two `copilot -p` sessions
  started together; request timestamps interleave
  (08:22:13.887 / 13.909, 16.319 / 16.672, ...), plus the driving session:

  | requests | tokens  | session  |
  |----------|---------|----------|
  | 5        | 48,976  | 293c9e75 |
  | 5        | 48,895  | 39220fb7 |
  | 2        | 162,480 | 13338ed3 (driver) |
  | **12**   | **260,351** lserver total, **260,351** attributed, **0.000 %** error | |

- Cross-check vs CLI: lserver attributed **43** requests to 9c67329b;
  that session's own `session.shutdown.modelMetrics.requests.count` = **43**.
- Unattributed in the full log: 14 requests / 266 tokens, all the
  `17+25=?` health probe (no system prompt) — correctly NOT a session.
- **No L-server change needed** -> 35-I1 is moot.
- :trap: the fingerprint depends on the CLI prompt text; a CLI upgrade
  that drops `Session folder:` makes every row `NONE`.  The collector
  must report the NONE count as its own column so that regression reads red.
- :trap: files are `0600 bazhou`; the collector must run as root or bazhou.
  No retention in lserver (17 MB / 141 files at 2 days) — the collector
  should aggregate incrementally, not rescan forever.

## HITL detection (35 1.3) — graded on real prompts

| prompt | events.jsonl (last event) | pane |
|--------|---------------------------|------|
| `ask_user` | `tool.execution_start` `toolName:"ask_user"`, no matching `tool.execution_complete`; question = `.data.arguments.message` | "Copilot needs information." |
| permission | `permission.requested` (`.data.permissionRequest.fullCommandText`), cleared by `permission.completed` | "Do you want to run this command?" |
| folder trust | **events.jsonl DOES NOT EXIST YET** (only lock + workspace.yaml) | "Do you trust the files in this folder?" |
| WAIT at `assistant.turn_end` | NOT HITL — idle prompt | `❯` empty input |

Rule: `hitl = last_event==permission.requested OR open ask_user start`.
The folder-trust case is only visible in the pane; a live lock with no
events.jsonl is today's `NOLOG`, and for a routed slot it may be this prompt.
`user_input.requested` / `elicitation.requested` are **ephemeral** in the
schema (never written) — do not key on them.

## Commits / diff (35 1.4)

`rev-list <head0>..HEAD` counts every commit in the repo since the session
started, INCLUDING other sessions' and merges (cj07 driver: 4, one a merge
80c9259; all authored `root`).  The author is the same for every agent, so git
cannot say which session made a commit.  Scraping `[master abc1234]` out of
`tool.execution_complete` output was tried: the regex works on a positive
control (`[master 4ae0f7e]`) but found 0 hits in both cluster sessions — they
did not commit.  Ship the column as **repo-scoped** (`commits_repo`), and
make per-session attribution a later addition (a commit trailer
`Session: <uuid>`), not a guess.

## Phase 2 — as built (2026-09-26)

- Collector: `bin/orch-collect.py` (stdlib), `orch-collect.timer` 30s ->
  `/run/orch/sessions.json` (0600 root, dir 0700; PRIVATE, 33-D3).
  Incremental L-server index at `/run/orch/lserver-index.json` (reparsed
  once per boot since /run is tmpfs). Warm tick 0.09s; cold 0.2–2.3s.
- Schema: `bin/sessions.schema.json` v1. States WAIT/BUSY/ERR/NOLOG plus
  **HITL** (pending ask_user/permission on a live pid) and **DEAD** (lock
  present, pid not copilot — the stale-lock-after-abort case, which the
  `ghcp` recipe shows as its last log word).
- `hitl.pending=null` means unknowable: a live session with no
  events.jsonl yet (the folder-trust prompt precedes the log).
- lserver liveness reads `/proc/net/tcp` for a LISTEN on :11434 — a file
  read, so a wedged listener cannot hang the tick (bounded without timeout).
- Fleet: `recipes.sh sessions` = `fleet-ssh.sh -R cat` + `orch-collect.py
  --render`. No tier split — container tier has 0 session dirs.
- Install: `bin/service-provision.sh` step 7b.
- Verified: 7/7 payloads schema-valid; lserver kill on c16 -> red DOWN
  within one tick; restored.
- Pending: per-session commits need a `Session: <uuid>` commit trailer
  (commits_repo is repo-scoped); folder-trust HITL visible only in pane.
