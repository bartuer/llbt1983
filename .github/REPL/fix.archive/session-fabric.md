# session fabric — a GHCP CLI session is a named, capped, attachable tmux slot

Plan 34 deliverable. All numbers MEASURED 2026-09-26 on cj06
(`CPC-bazho-Q7NLZ`, tmux 3.6, copilot 1.0.88), peer cj08.
Tool: `bin/orch-slot.sh` (= `bin/plan-route.sh slot …`).
Test: `.github/REPL/34.session.fabric.test.sh <box> <peer>` → 21/21 PASS.

## 1. Grammar — `host+repo+plan+WI`, `.` inside a field written `,`

> **Superseded 2026-10-02 (plan 34 Phase 3):** new slots are `<host>_<plan#>_<wi>`
> (`c02_266_monitor`). The `+` form below now lives only in the session env
> `ORCH_SLOT`, and legacy `+` session names still parse.

    cj06+cluster+34,session,fabric+1,2   <->  (cj06, cluster, 34.session.fabric, 1.2)

What tmux 3.6 does to each separator (`new -s X`, then `ls`, then `has -t =X`):

| separator | stored as | `has -t =given` | verdict |
|-----------|-----------|-----------------|---------|
| `.` | `_` | NO | rewritten (33-F2) |
| `:` | `_` | NO | rewritten — also a tmux target separator |
| `@` | `.`→`_` only, `@` kept | NO (`.` in WI) | — |
| `~` | kept | NO (`.` in WI) | — |
| `_` `-` | kept | ok | occur INSIDE fields (`2.2-original`, `_` in names) |
| `+` | kept | ok | **chosen field separator** |
| `,` | kept | ok | **chosen stand-in for `.`** |

`+` and `,` occur in no host alias, repo dir, plan filename or WI id (grep
over `~/.ssh/config`, `/workspace`, `.github/REPL/*.org.txt`), so the split
is unambiguous. `slot name` refuses a field holding either.

The SAME string is the CLI `--name`; `copilot --resume=<name>` is an exact
match and found the session (same uuid) — one name for tmux and CLI.

:trap: **Target `=NAME:`, always.** Bare `-t NAME` prefix-matches:
`has -t cj06-cluster-34` returned 0 when only `cj06-cluster-34-1_2`
existed. `=NAME` without the trailing `:` is refused by `send-keys`
("can't find pane") while `has-session` accepts it — a test on
`has-session` alone would have shipped a broken `send-keys`.

## 2. Slot model — the tmux server IS the registry; cap = 5, flat

- One tmux server per box: root's default socket, the same server
  `plan-route.sh` already uses. (The lserver sits on the human's socket,
  `/tmp/tmux-1000/default`; slots do not touch it.)
- A slot = any session whose name has 4 `+` fields. No `slots.json` —
  a second registry is a second truth that drifts. `ls` derives it live.
- Cap `ORCH_SLOT_CAP=5`; the 6th `start` exits 1 with
  `REFUSED 5/5 slots held: <names>`.

**Why flat and not model-weighted (answers 34-I1).** The 33-F5 cliff
(6 opus → 429) did NOT reproduce against this box's lserver:

| probe | result |
|-------|--------|
| 1/5/6/8 concurrent opus-5-5, tiny prompt | 1/1, 5/5, 6/6, 8/8 `200` |
| 5/6 concurrent opus-5-5, ~25k-token prompt | 5/5, 6/6 `200`, ≤4.7 s |
| 6 concurrent real `copilot -p` (opus-5-5) | 6/6 `OK`, 3 s wall |
| lserver log tally, 144 responses | 143 `200`, 1 `success=false` (no 429) |

So at 5 slots the cap is not rate-bound here; a model weight would be a
guess wearing a decimal point (R-AWAIT). Keep a flat 5 (the user's number)
and let plan 35's telemetry bring a 429 row if one ever appears — the
cap is one env var.

## 3. Liveness — foreground process first, pane text second

`pane_state` now asks tmux `#{pane_current_command}` first: a bare shell
in the foreground = `EXITED`. MEASURED: after killing a CLI the prompt
line gained trailing text (`…#   gpt-54-mini`) and the old text-only
check flipped back to `running` on a dead agent. `tmux ls` keeps listing
the dead slot, which is why `ls` pane-reads.

`start` on an EXITED slot resumes it: `--resume=<ORCH_SID>` — measured
the resumed CLI's argv carries the stored uuid.

## 4. G4 — name <-> uuid, both ways, no new store

| direction | source |
|-----------|--------|
| name → uuid | `tmux show-environment -t =NAME: ORCH_SID` (set with `new -e` at start) |
| uuid → name | `~/.copilot/session-state/<uuid>/workspace.yaml` `name:` (CLI writes `--name` there, `user_named: true`) |

`start` mints the uuid and passes `--session-id` so it is known BEFORE
the CLI runs. uuid → name survives the tmux session dying.

## 5. Attach matrix

| client | command | tested |
|--------|---------|--------|
| terminal | `orch-slot.sh attach <name>` → `ssh -t <host> tmux attach -t =NAME:` | **yes** — 5/5 from cj08, client parent `sshd` |
| emacs | `ansi-term` / vterm running the same command | **yes** — emacs 30.1 `-Q` ansi-term on cj08, client `eterm-color` on cj06 |
| VS Code | Remote-SSH to `<host>`, terminal runs `orch-slot.sh attach` | **no** — no VSC on the fleet; same ssh-pty mechanism as row 1 |

Shared by construction: attach never passes `-d`. Two clients held one
slot at once (terminal + emacs, measured) without stealing it.

:trap: **the plan said `<box>u`; the cj island has no `u` alias.**
`ssh cj06u` → `Could not resolve hostname`. Slots live on root's socket,
reached by the bare alias (`cj06` → distro:2200 as root), so attach uses
the bare name — that is also the only name the grammar's `host` field holds.
