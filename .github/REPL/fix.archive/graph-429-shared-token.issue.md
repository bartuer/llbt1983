# Graph 429: Graph throttles the owner's REQUEST RATE, and the Teams callers make too many requests as a group

**Symptom (2026-11-18 08:29-08:31Z, helix).**  Sending the zh_CN playbook brief to Wan-an Zheng (wazheng) in a
Teams 1:1 failed with `CHAT_ERROR Graph HTTP 429` after chathook's own 3 tries.  Two minutes earlier a directory
lookup (`/users?$search=...`) on the same token returned `"Too many requests. Please try again later."` twice.
The LLM endpoint (lserver, :11434) is NOT involved: this 429 is Microsoft Graph throttling requests made as the
owner.

**The token is not the problem** (owner 08:39Z: "purl use tserver, so the token should share in tserver, our ADO,
Copilot, Substrate has no such token throttle issue").  Every caller already gets its token from tserver
(`fleet-token.sh graph` -> `http://127.0.0.1:11435/token/graph`, 200 on c04 and helix 08:4xZ), the same broker that
serves ADO, Copilot and Substrate tokens without any 429.  Minting is shared and fine.  What Graph limits is the
number of Graph CALLS made as one user (per user, per app, per chat), across every box -- ADO / Copilot / Substrate
see a far lower call rate from us, and their limits are not per-chat-resource like Teams messages.

## Why it happens

One user, many independent Graph callers, each with its own private retry and no shared call budget:

| caller (MEASURED 08:3xZ) | where | cadence |
|---|---|---|
| `link serve` (Teams field) | officeagent-on on helix, c01, c04, c07, c08 | `cadence()`: 1 s for 120 s after a message, then doubling to `--interval` |
| `room serve --chat 48:notes` (room bridge) | c04 tmux `chathook-bridge` | every 15 s + one bridge child per room |
| `link send` / `reply` / turn reports / zips | any box, on demand | bursts: one POST per turn report, file PUT + card POST per file |
| ad-hoc purl / Graph calls (`/users`, `/me/chats`) | sessions | on demand |

- Every `link serve` polls the SAME chat (48:notes) and re-reads the whole day each tick
  (`teams.ts poll()`, `$top=50` + nextLink until older than `since`).  5 fields + the bridge = 6 identical reads.
  During a demo every field is "hot" (a message in the last 120 s), so all 6 drop to the 1 s fast cadence at once.
- `teams.ts request()` handles 429 by `pause(5 * (attempt + 1))` and gives up after 2 retries (5 s, 10 s).  It
  ignores `Retry-After`, and the pause blocks only that one process; the other callers keep going.
- `cadence.ts` itself says "kiss: geometric back-off; upgrade when Graph 429s appear at 1 s".  They now appear.
- Graph throttles per user and per app across ALL of them, so one burst (a demo with 3 playbooks posting turn
  reports + 5 pollers at 1 s) starves an unrelated send like this 1:1 brief.

## What purl / tserver already have, and what is missing

- purl's own HTTP is curl (`--retry`, honours `Retry-After`; purl.sh l.372-375) and `recipes/m365.py` backs off
  `[5, 15, 30, 60]` on 429/503 (l.81-106).  Both pace ONE process only.
- chathook does not go through purl for Graph calls: it shells `curl` itself (`src/providers/teams.ts
  Graph.request`) with the fixed 5/10 s pause above.  Only the token comes from tserver.
- tserver hands out tokens; it never sees the Graph calls, so it cannot see or share a 429.

## Fix direction (the issue purl is to fix)

1. **Shared 429 state where the token already is: tserver.**  tserver is the one per-box broker every caller
   already asks (fleet-token.sh never caches to disk, by design), so it is the natural place for a per-resource
   "blocked until": a caller that gets 429 reports `POST :11435/throttle/graph {retry_after}`, and `GET
   :11435/token/graph` (or a cheap `GET :11435/throttle/graph`) returns the remaining wait.  Graph's limit is per
   user across boxes, so a box also benefits from its island peers' reports (tserver already has a peer route).
2. **Honour `Retry-After`** in `Graph.request` (curl `-w '%header{retry-after}'`) instead of fixed 5/10 s.
3. **Senders outrank pollers**: a pending send/reply (human-visible) skips the bucket wait that pollers obey, so
   a 1:1 answer is not starved by idle polling.
4. **Cut the duplicate reads (the biggest lever)**: one poller per chat per island, the others read its inbox (or raise the fields'
   `CHATHOOK_FAST` from 1 s to 3-5 s while >= 3 fields share 48:notes).
5. **Measure**: count 429 per caller per hour (one log line `GRAPH_429 <caller> <retry-after>`), so the next
   demo shows whether the budget holds.

## Repro / evidence

- helix 08:29Z: `node src/cli.ts link send "<zh note>" --chat 19:19b476d3-..._3cd85841-...@unq.gbl.spaces
  --file /tmp/三个Playbook简介.html` -> `CHAT_ERROR Graph HTTP 429`.
- helix 08:29Z: `curl .../v1.0/users?$search="displayName:Wanan"` with `fleet-token.sh graph` -> 429 x2;
  `/me/chats?$expand=members` right after -> 200 (the 1:1 chat was found there).
- Pollers on the token at the time: workspace-chat link serve on helix c01 c04 c07 c08 (`systemctl is-active
  workspace-chat-field` active; c02 inactive), c04 `room serve --chat 48:notes`.
