# fleet-top: one live cluster session map, pulled over ssh (plan 39)

MEASURED 2026-09-27, driver **c01** (WSL tier), 10 ODSP boxes
c00-c08 + c17, real copilot sessions running the whole time.
Tool: `.github/REPL/39.odsp.proof.py 600` (plan 39 C.1).

## What it is

```
bin/fleet-top.py [-b BOXES]            live screen, htop-style
bin/fleet-top.py --json   [-b BOXES]   merged {box: doc|{"down":why}} once
bin/fleet-top.py --stream [-b BOXES]   one merged-map JSON line per change
```

For each box the viewer keeps ONE long-lived
`ssh -o BatchMode=yes <box>wsl python3 -u - --watch < bin/orch-collect.py`.
The collector is sent on stdin, so the box's checkout HEAD does not
matter and nothing is written on the box.  The box emits NDJSON: a `snap`
(the whole sessions.schema.json v1 doc) when something changed, and an
`hb` every 15s.  There is no hub, no HTTP port (39-F1: a new port does not
cross boxes), and no unit.  When no viewer is attached the cost is zero.

## The numbers (C.1, 654s wall, 200 probe flips)

| measure | result | budget |
|---|---|---|
| change -> viewer latency, median (all boxes) | **0.307 s** | < 2 s |
| p90 / max | 0.980 s / 1.226 s (c08) | |
| worst watcher CPU on any box | **0.43 % core** (c01: 2.81 s / 656 s) | < 1 % |
| best watcher CPU | 0.13 % (c08, no sessions) | |
| viewer CPU (fleet-top.py) | 1.21 s / 654 s = **0.19 %** | |
| its 10 ssh clients | 0.33 s = 0.05 % | |
| missed probe flips | **0 / 200** | 0 |
| final viewer state vs `recipes.sh ghcp` (wsl sessions) | **10/10 boxes identical** | 0 diffs |

Per-box medians ranged 0.099 s (c07) to 0.957 s (c03).  The spread
comes from where the change falls in the collector's 1 s stat tick,
not from the link: the latency is up to one tick plus about 0.1-0.3 s
of ssh/asyncio.

Real sessions were seen flipping on the viewer during the run: c01
`7d0cfcfa BUSY->WAIT->BUSY->WAIT->BUSY->WAIT` and
`ad4c45f8 BUSY->HITL->BUSY->ERR`.  So HITL shows up live too.

How it was measured: each box has one persistent control ssh, opened
before the clock starts so no handshake is counted.  Once a minute
(staggered) that shell starts `exec -a copilot-fake-39c sleep` plus an
`inuse.<pid>.lock` in a scratch dir, `/tmp/39odsp`.  The dir is added to
the real globs through `--remote-env ORCH_STATE_GLOBS`, so the real
session-state is never written.  Each probe is timed from writing the
command to reading the viewer stream line that shows BUSY/live, then the
same for `kill` -> DEAD.  Both ends use the driver clock, so there is no
clock skew and every sample is an upper bound.

## Fan-out: cold vs warm

`fleet-top.py --json` over the same 10 boxes, measured at the start of the session:

| run | wall |
|---|---|
| first (cold) | **22.9 s** |
| 2nd, 3rd | 2.11 s, 2.01 s |
| each box alone, all in parallel | 1.40-2.19 s |

So a one-shot map costs about 2 s, and that is ssh setup plus the first
full events.jsonl parse (39-F2, 39-F3).  The cold 22.9 s was not
reproduced and was not diagnosed.  A persistent viewer pays this only
once, and after that the latency is the numbers above.

## :trap: A box can be DOWN on the first try and fine after that

During the C.1 run, c03's first viewer ssh exited `rc=255 (no snap)` with
no stderr.  Checked right after the run: `ssh c03wsl` succeeds, 11 days
up.  The viewer's reconnect-with-backoff brought it back, and c03 then
delivered 20/20 probes (median 0.957 s).  So one `down` in a
`--json` snapshot is an observation, not a verdict (R-FLEET).  Re-run
that box before you act on it.  A consumer of `--stream` gets the
recovery for free.

## Scope limits (not bugs)

- The collector reads the **WSL** session-state globs only.  Container
  sessions (`c1:`... in `recipes.sh ghcp`) are not in the map.  The
  ghcp cross-check above compares `w*` entries only.
- `age_s`/`idle_s` are left out of the change test, so the viewer ages
  them itself: value + (now - collected_at).
- lserver/wserver busy columns and the allocator that reads `--json`/
  `--stream` are the next plan (39 "Out of scope").

## Groups: a room chan is a group (plan 39 D-F)

- GROUP = the room chans a session last posted `join` on (not `leave`).
  It comes from ONE `room.sh rooms` per `cli -r`.  There is no group
  file and no daemon.  If the hubs are down, the group is `-`.
- `cli <group>` opens a tiled grid of the members.  It refreshes first,
  because membership is the point.  Leaving is
  `room.sh -c G post leave`; the next `cli G` drops that pane.
- Measured (F.2, 2026-09-27, cj07, `CLI_NOATTACH=1` + `tmux list-panes`):
  room_implment 3 panes -> u2 leave -> 2 -> u2 rejoin -> 3.
- :trap: `cli -r` lists tmux panes only.  A vterm session
  (`session_stub` on c01) is in `session_top` but has no row there, so
  `-r` shows session_top x1.  `cli --all` finds it by its live
  `inuse.<pid>.lock` with no tmux ancestor.  Since 39/F `--all`
  regroups `$REG.all` too, so it shows `session_stub  -  session_top`,
  and finished workers (39/A-C) show an EXIT timestamp.

## `watch -c -n 2 cli` = session htop (39/H, 3d5304c d3a40dd)

- Plain `cli` reads only local files (~26 ms, no ssh).  It touches
  `$REG.feed.read` and lazily starts `bin/cli-feed.py` (fleet-top
  --stream -> 7-field `$REG.top`).  The feeder exits 300 s after the last read.
- ACT sorts first: ASK<PERM<ERR<STALL<IDLE<DEAD<GONE.  STALL = BUSY > 600 s.
  IDLE = WAIT > 120 s while a room task is claimed `by=` that session.
- `watch` hands the child a pipe with no env marker, so colour is decided
  by /proc comm of the parent (`watch`).  Use `-c`, or CLI_COLOR=0.
- Pitfall (fixed in d3a40dd): the first stream line has all remote boxes
  `down: connecting`.  Map that to '' (keep PROBE state), not GONE.
- Live 2026-09-27 09:11: IDLE cj10 36-agent-room, WAIT 2h, owing 40/A.4
  after shipping it (63ac6e9).  This is the "stopped without posting done"
  case, now visible on one screen.
