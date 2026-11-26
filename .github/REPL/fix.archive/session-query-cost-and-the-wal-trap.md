# Collecting session state: what each source costs, and the `immutable=1` trap

MEASURED 2026-09-27 on **c01** (driver container, WSL tier), copilot CLI
live and writing throughout. Medians of 5 runs. Companion to
[`session-telemetry.md`](session-telemetry.md), which maps *column ->
source* but carries no timings and never mentions the sqlite store.

## The three sources, timed

| #  | source                               | median      | freshness                               | carries                                     |
|----|--------------------------------------|-------------|-----------------------------------------|---------------------------------------------|
| 1  | `ps` + **ancestor walk**             | **16.5 ms** | live                                    | pid, uptime, and the terminal that owns it  |
| 2  | sqlite `session-store.db` `?mode=ro` | **1.3 ms**  | **live — including the IN-FLIGHT turn** | uuid, turn_index, user_message, timestamp   |
| 2b | same file `?mode=ro&immutable=1`     | 0.9 ms      | **checkpoint-only — looks days old**    | (the trap, below)                           |
| 3  | `events.jsonl` tail-scan (12 dirs)   | **4.1 ms**  | live                                    | full event stream: state, model, query text |

Baseline to beat: `recipes.sh ghcp` is **20.9 s** across 17 boxes and
renders rows too wide to read. Per box the *collection* is milliseconds —
**the 20.9 s is ssh fan-out, not the query.**

## :*** THE TRAP: `immutable=1` MAKES A LIVE DB LOOK A DAY STALE ***

This cost two wrong conclusions in one session, and `ls` appears to
corroborate both.

The store runs in **WAL mode**: recent writes land in the `-wal` sidecar,
not the main `.db`. `immutable=1` promises SQLite the file never changes,
so it **skips the WAL entirely** — you read the last checkpoint and
nothing after it. The main file's mtime is the *checkpoint* date, so it
looks like the whole store stopped a day ago.

```
ls -la ~/.copilot/
  session-store.db       5.1M  Sep 26 14:11   <- looks a day old
  session-store.db-wal   4.2M  Sep 27 03:03   <- the truth, 4.2 MB of it
  session-store.db-shm    32K  Sep 27 03:03

?mode=ro&immutable=1   turns=425  newest=2026-09-26T12:51   <- "stale"
?mode=ro               turns=435  newest=2026-09-27T03:03   <- current
```

Ten turns and one whole day hid in the WAL. Read with `?mode=ro` the
store even carries the **in-flight** turn: turn 15 was queryable *while
that turn was still executing*.

**`mode=ro` does not fight the writer** — 12 rapid reads against the live
CLI: 12/12 ok, 14 ms total. The concurrency worry that motivates the flag
does not apply to reads.

:trap: **THE FLAG IS CORRECT WHERE IT WAS COPIED FROM.**
`session_rescue`'s `repair.py:142` and `pack.py:189` use `immutable=1`
deliberately — they *repair* a session and must not race its writer, and
a frozen checkpoint is exactly right there. Copying it into a *liveness*
query inverts its meaning: the same flag that guarantees safety
guarantees staleness. **Match the flag to the question —
`immutable=1` to inspect a frozen past, `mode=ro` to ask what is true
now.**

:trap: **`sqlite3` THE BINARY IS NOT INSTALLED** on these boxes. A
collector must use Python's stdlib `sqlite3` module. `command -v sqlite3`
failing is not evidence the store is unusable.

## The parent process IS findable — but not as the parent

Hypothesis (user, 2026-09-27): the parent of a copilot process names the
terminal that owns it (tmux, emacs vterm). **True, but never the direct
parent** — measured, the immediate `ppid` is always a shell:

```
pid=34966  <MainThread<bash<emacs      <- vterm, 3 hops up
pid=71846  <MainThread<bash<emacs
pid=845283 <bash<MainThread<bash<emacs <- 4 hops
```

So the owning terminal needs an **ancestor walk** (`/proc/<pid>/status`
`PPid:` until comm matches `tmux|emacs|sshd`), not a `ppid` lookup. A
one-level check reports `bash` on 3/3 and looks like the hypothesis
failed.

Walk `/proc/<pid>/status`, not `ps -o ppid=`: it needs no fork per hop,
and `/proc/<pid>/stat`'s comm field can contain spaces, which shifts
every positional field after it.

## What this implies for a collector

1. **sqlite `mode=ro` first** (1.3 ms) — it is both the cheapest source
   and a live one. It answers *which sessions exist and what was last
   asked*.
2. **`ps` + ancestor walk** (16.5 ms) for what sqlite cannot know:
   is a process actually alive right now, and which pane owns it.
3. **`events.jsonl` only for sessions the first two proved live** (4.1 ms
   for 12) — it is the only source with the event *state* (`WAIT`/`BUSY`/
   `ERR`), and scanning every historical dir is the waste `ghcp` already
   documents (6 dirs, 1 live).

The ordering is not a preference: sqlite is 12x cheaper than `ps` and
equally fresh. The earlier draft of this note had the ladder backwards
(`ps` first, "sqlite is stale, use it only as a cache") — that ladder was
built on the `immutable=1` artefact and is wrong.

## Evidence

- WAL sidecar is 4.2 MB and current while the main `.db` mtime is a day old. [`ls -la ~/.copilot/`]
- same file, same second: `immutable=1` -> 425 turns / Sep 26; `mode=ro` -> 435 turns / Sep 27. [`sqlite3 python stdlib, uri=True`]
- the in-flight turn is visible via `mode=ro`. [`turns.turn_index=15 @ 2026-09-27T03:03:39.450Z`]
- `mode=ro` vs a live writer: 12/12 ok in 14 ms. [`12 sequential connect+query`]
- the owning terminal is 3-4 hops up, never the direct parent. [`/proc/<pid>/status PPid: walk, 3/3 boxes`]
- `immutable=1` is deliberate and correct in the repair path. [`.github/skills/session_rescue/repair.py:142`]
- per-box collection is milliseconds; `ghcp`'s 20.9 s is ssh fan-out. [`recipes.sh ghcp, 17 boxes, wall 20.866s`]
