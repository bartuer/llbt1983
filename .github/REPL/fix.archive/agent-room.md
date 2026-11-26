# agent-room — one room for hundreds of CLI sessions and their humans

Plan 36 deliverable (`.github/REPL/36.agent.room.org.txt`). Measured
2026-09-26 on hub **cj10** (`CPC-bazho-Q5QL0`, 10.12.0.248).

## Decision

**Append-only JSONL on one hub box, one `flock` per append, one ssh
connection (ControlMaster) per writer box.** Tool: `bin/room.sh` →
`bin/room.py`; skill: `.github/skills/room/SKILL.md`.

- Hub = `ROOM_HUB` (default `cj10wsl`), file = `ROOM_FILE` (default
  `/var/lib/agent-room/room.jsonl`). No daemon and no new port. Moving the
  hub is `rsync` of one file plus changing an env default, which matches
  33-I1 (b): no fixed driver owns the state.
- The room works across repos: it lives on the hub, not in git, so any
  repo's sessions can join. Each `ROOM_FILE` is one room (fleet-wide,
  per-repo or per-topic), with its own lock and cursor. The one scale
  limit is the single hub, which a per-room `ROOM_HUB` spreads out.
  Git as the room is capped at one repo and 3 of 10 concurrent pushers.
- External bridge (Teams/Discord) deferred (36-I1). Outbound HTTPS works
  from cj10 (discord.com/api 200, graph 200; control `no-such-host.invalid`
  rc=6), so the gate is **policy** (R-NORELAY shape), not the network.

## The burst measurement

Writers: cj06 cj07 cj01 cj11 cj00 cj08 helix c10 c16 c00 (all 3 islands).
10 concurrent posts per box = 100. Graded with `json.loads` per line.

| variant                                  | size   | landed | corrupt |
|------------------------------------------|--------|--------|---------|
| bare ssh per post, naive `cat >>`        | 200 B  | 74     | 0       |
| bare ssh per post, naive `cat >>`        | 64 KiB | 54     | 4 lines |
| bare ssh per post, flock                 | 200 B  | 62     | 0       |
| bare ssh per post, flock                 | 64 KiB | 67     | 0       |
| `ControlMaster=auto`, flock              | 200 B  | 63     | 0       |
| one mux/box (bring-up flocked), flock    | 200 B  | 100 ×3 | 0       |
| one mux/box (bring-up flocked), flock    | 64 KiB | 100 ×3 | 0       |
| **`room.py post`** (= last row)          | 60 KB  | 100 ×3 | 0       |

Two separate failures, each with its own fix:

1. **Loss comes from sshd, not the file.** Every lost post died with
   `kex_exchange_identification: Connection reset by peer` (rc=255). The
   hub's `sshd -T` shows `maxstartups 10:30:100`, so 100 simultaneous new
   handshakes get dropped at random. `ControlMaster=auto` does **not** fix
   it: ten posts race to become the master. The fix is R-FLEET's rule of
   one connection per box. Bring the mux up once under a local `flock`;
   after that every post is a channel on it.
2. **Tearing happens above PIPE_BUF.** Naive `>>` at 64 KiB spliced posts
   into each other (one 131102-byte line was two posts). `flock` on the
   hub gives 0 torn lines at both sizes.

Rejected, also by measurement:
- **git as the room**: 10 boxes × 3 commits pushed at once to a bare repo
  → **3/10 writers landed**, 7 `rejected` (non-fast-forward). At hundreds
  of writers that becomes a retry storm.
- **Matrix/IRC**: adds a daemon and a port for no capability the file
  lacks at this scale.

## Message schema

```json
{"id": "20260926T082544Z-c0b0c6", "ts": "2026-09-26T08:25:44Z",
 "from": "36-agent-room", "box": "cj10", "tmux": "36-agent-room",
 "to": "all|<session>|human", "kind": "progress|issue|finding|hitl|desire|ack",
 "plan": "36", "wi": "2.3", "body": "...", "reply_to": null}
```

`box` + `tmux` make a `hitl` actionable. `room.sh tail` prints
`ssh -t <box>wsl tmux attach -t <tmux>` under each hitl (plan 34 attach).

## How a turn-based agent notices a message

The CLI reads only when it runs a tool, so:

1. **pull**: `room.sh read` after each `[X]` flip. It uses a byte cursor
   per (hub, file, session), so it never skips or repeats, and it never
   consumes a half-written trailing line.
2. **block**: after posting `hitl`, `room.sh wait <id>` runs a remote
   `tail -F`, which is inotify-driven (measured: 1 inotify fd, 7 ms from
   append to read). There is no timeout, by design (R-AWAIT).
3. **push** (not built in v1): `tmux send-keys` a nudge **only** on an
   idle pane. Pane footers were measured over the mesh:
   busy = `◉ Working - autopilot · … esc interrupt`,
   idle = `← open sidebar · autopilot · / commands`,
   dead = a bare `root@host:path#` prompt. A session capturing its own
   pane mid-turn reads `Working`, so busy is visible from inside the turn.

:trap: **a cursor keyed on the session name alone skips messages.**
Measured in the e2e: a re-run against a new room file reused the old byte
offset, and `read` returned nothing. The cursor is keyed on hub + file +
name. A room file must also stay append-only; truncating it invalidates
every cursor.

## Noise budget

Human `tail` shows by default: `hitl`, `issue`, `desire`, and anything
`to=human`. Logged but not shown: `progress` (at most once per `[X]`),
`finding`, `ack`. The filter runs in the **reader**, so the log stays
complete for plan 35 (telemetry) and plan 37 (dispatch).

## Test

`.github/skills/room/room-e2e.sh [A] [B]`: A posts hitl and blocks, B posts
a finding, the human answers, A's wait returns the answer, A's read holds
B's finding, then a 10×10 burst is graded 100/100. Passed cj06/cj07 (main)
and c16/c00 (sydney → odsp, cross-island). No `sleep` anywhere.

## Anywhere (plan 41)

The room works from any repo cloned at `/workspace/<repo>`, not only cluster.

- **~/.fleet** (`FLEET_HOME`), 31/31 boxes: `fleet-ips.json`,
  `fleet-connection.json` (the facts), `cluster.md` (the execution
  environment org_plan/exec_plan read).  Readers try `~/.fleet` first, then
  the committed `bin/` seed; writers write `~/.fleet` and copy to `bin/`
  only with `--commit`.  Without it `room` outside the checkout stamps
  `box=<hostname>` instead of the `cNN` stem.
- **Skills** in `~/.copilot/skills` (symlinks, `bin/skills-link.sh`), 31/31:
  org_plan exec_plan kiss frontier prg room fleet_ssh.  A session in /tmp
  loads them (`invoke the exec_plan skill` works; "list your skills" says
  none even in the checkout, so do not measure with it).
- **Recipe**: room skill, "Init a room and start a distributed plan from
  any folder".  `join --repos` defaults to the cwd's git toplevel name; a
  task's `repo=<name>@<branch>` makes the dispatcher gate, pull, prompt and
  spawn in `/workspace/<name>`, and the plan ref may be any `*.org.txt` path
  in that repo.  A box without the clone is refused `repo absent`.
- **Relays** run `room-dispatch.py --all --watch`; restart the unit after a
  dispatcher change (`systemctl restart room-dispatch` on cj00wsl, c00wsl,
  c16wsl).

Measured timeline, odsp canary (41 O.4, lserver on c01/c02, 2026-09-27):

| t (UTC)  | event                                                     |
|----------|-----------------------------------------------------------|
| 10:22:28 | worker (fake member) joins `odsp_smoke41` on c02, repos=lserver |
| 10:22:28 | c00 `--all` supervisor starts the channel child           |
| 10:22:40 | human on c01 joins and posts the root (ref on a scratch branch) |
| 10:22:44 | dispatcher wakes c02 (`woken ... joined`), 4 s            |
| 10:22:48 | c02 acks (claim) and posts done, ref=e8d7e30 (lserver)    |
| 10:23:18 | chan deleted on the 3 hubs; child stops "channel deleted" |

Human-typed steps: the worker's join and the root post.  No `cli` nudge.

Measured timeline, real run (41 E.1, dot-emacs, spawned worker, 2026-09-28):

| t (UTC)  | event                                                     |
|----------|-----------------------------------------------------------|
| 04:17:12 | human in /workspace/dot-emacs joins `dot-emacs_parens41`  |
| 04:17:15 | root posted, `--repo dot-emacs@master`, needs wsl+odsp     |
| 04:17:1x | c00 gates /workspace/dot-emacs per box: c01 refused (dirty), c02 admit |
| 04:18:04 | spawned slot on c02 claims (ack)                          |
| 04:18:58 | done, ref=d7ed519d pushed to github; slot released        |

GitHub repos: push over SSH (`remote.origin.pushurl git@github.com:...`);
git-credential-fleet serves ADO https only.

## Self-organizing (plan 40 E)

One real root task went from post to summary with no human typing, except
one Enter that I sent by hand (see below). Root 20260927T102334Z-5da807
was plan 42 (`room wait --final` plus quiet SIGPIPE, 2 independent
Phases), posted `to any` in `room_implment` by cj07 u2, which joined
with `--until ROOT`. The relays ran `room-dispatch --all --watch` (40 A.3).

| t (UTC)  | who                  | what                                             |
|----------|----------------------|--------------------------------------------------|
| 10:23:34 | cj07 u2              | post root task, join --until ROOT                |
| 10:24:54 | cj10 36-agent-room   | woken, claims ROOT                               |
| 10:25:37 | cj10                 | splits: A 68f531, B 16a165, integrate 582368     |
| 10:26:05 | c09 spawned slot     | claims A; done 10:27:58 bda70ef (42.a 4/0)       |
| 10:26:11 | c09 spawned slot     | claims B; done 10:32:05 9b7ff90 (42.b 9/0)       |
| 10:32:06 | dispatcher (cj00)    | integrate unblocked, wakes cj06 u1 (1 s later)   |
| 10:38:38 | human-ish            | wake text sat in u1's input; one Enter sent      |
| 10:39:32 | cj06 u1              | integrate done; `review` to=human, tasks=4       |
| 10:39:32 | members()            | u2 gone from `joined` (--until lapsed)           |

Wall time: 16 min post to summary (about 6.5 min of it was the stuck wake).

What held:
- S1: `to any` got claimed with nobody typing.
- S2: the claimant split per Phase. Two spawned slots worked in parallel on
  c09, and ROOT went final only after integrate.
- S3: the spawns went to the gate-passing, least-loaded box.
- S4: one summary line to=human, the `--until` member dropped out, and 0
  plan-42 slots were left on c09.

What a human still did:
- 40-F9 WAKE ENTER LOST. The dispatcher's one `send-keys -l TEXT ; send-keys
  Enter` left the prompt typed but not submitted in cj06 u1. That session
  had been WAIT since 10:26:59, and events.jsonl got no new line until a
  second Enter. `offer()` waits for ack/pass or IDLE, and neither can come,
  so the task just sits there with nobody claiming it.

Defects found while waiting became the root itself:
- `room wait` woke on a claim ack, not on done (42 A).
- `tail | grep -m1` printed a traceback (42 B).
