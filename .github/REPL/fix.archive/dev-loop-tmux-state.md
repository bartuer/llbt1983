# What `STATE=BROKEN` means (dev-loop-tmux status)

Asked twice in this project, so it is written down rather than
re-derived from source each time.

`OfficeAgent/scripts/dev-loop-tmux.sh status` delegates to
`dev-loop-tmux-status.sh`, which emits one of three verdicts:

| STATE | rc | means |
|-------|----|-------|
| `HEALTHY` | 0 | every check below passed |
| `ABSENT`  | 3 | no session at all — nobody ran `start` |
| `BROKEN`  | 4 | a session exists but something about it is wrong |

**`BROKEN` is the DEFAULT.** `dev-loop-tmux-status.sh:81` opens with
`STATE=BROKEN; RC=4` and only promotes to `HEALTHY` after **eight**
checks pass, in this order:

1. exactly 1 session named `api-server`
2. exactly 1 pane
3. pane not dead
4. pane tty is a real `/dev/pts/*`
5. **at least one `dev-loop.sh` running**
6. loop's tty == pane's tty
7. both ports up (ext 6010, int 6011)
8. sentinel pid == loop pid

The `REASON=` field names the first check that failed, so it tells you
*where* in that ladder you are.

## Our case, 2026-09-13

    STATE=BROKEN REASON=session exists but no dev-loop.sh (stopped?)
    sessions=1 panes=1 pane=%0 pane_tty=/dev/pts/0 dead=0
    loops=0 loop_pid=none port_6010=0 port_6011=0

Checks 1–4 pass. Check 5 fails: `loops=0`.

**In plain terms: the tmux session is perfectly healthy and completely
empty.** `tmux attach -t api-server` works right now and drops you at a
shell prompt. The thing the session was *created to supervise* —
`dev-loop.sh` — started and exited.

## Why this granularity matters

It separates three failures that a coarser check would conflate:

- `ABSENT` — nobody started it
- `BROKEN` / `loops=0` — session fine, **process gone**  ← us
- `BROKEN` / `ports ext=0 int=0` — loop running but not serving

Each needs a different fix. "The api-server is down" covers all three and
tells you nothing.

## The trap it protects against

A pane with output looks alive. Ours had 9 non-empty lines, and those
lines were dev-loop's own crash:

    [dev-loop] initial compile + sync...
    === Fixing workspace symlinks ===
    [dev-loop] received EXIT, stopping sidecars + server...

So a pane-line-count check reports "9 lines, looks good" on a corpse.
**Gate on `STATE`, not on pane content** — the pane count is only useful
for distinguishing a blank session from a scrolled one.

This is the same family as the `lserver` empty-pane bug, wearing the
opposite face: there a live port hid a dead pane; here a live pane hides
a dead process.

## The cause behind this particular symptom

`dev-compile.sh` exits 1 at the symlink step because
`node_modules/@officeagent` does not exist, and `set -e` kills the loop
(see `dev-compile-bare-return-set-e.md`). So `BROKEN/loops=0` is the
**symptom**; the missing dependency tree — behind the ADO feed
credential — is the cause.

`STATE` is derived, not durable: the moment `node_modules` lands and
`dev-loop-tmux.sh start` runs, the same command should print
`STATE=HEALTHY` with `loops=1` and both ports up. `bin/harness-h2.sh`
gates on exactly that, so the verdict is never re-judged by eye.
