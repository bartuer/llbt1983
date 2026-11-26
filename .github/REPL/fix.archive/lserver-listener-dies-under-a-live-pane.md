# The lserver listener dies under a live pane, and the supervisor refuses to fix it

MEASURED 2026-09-18 on **c01**, during plan 14's Phase 1/2 work. Not
induced — c01 was never a target of that session's mutation tests (c05
was the target, c04 the control). This is the fleet's own behaviour.

## What the gate saw

    BOX RG JQ PARALLEL LSERVER P11434 COMPL MCP P47390 TOKEN FTOKEN LSUPT MCPT GHCP EMACS VERDICT
    c01 y  y  y        BROKEN  NO     ok    sock up    mint  ok     ok    ok   y    y     GAP

`P11434=NO` and `COMPL=ok` **in the same row** reads like a bug in the
gate. It is not. The columns are probed in order, milliseconds apart, and
the listener came back *between them*: `ss` found no socket, then the
supervisor's 5-minute timer rebuilt the session, and the completion
probe — which runs after — got a real answer. **The row is a timeline,
not a snapshot.** Worth remembering before "fixing" a contradiction like
this.

## The underlying failure

    01:33:24Z STATE HEALTHY ... tmux_pid=5528 listeners=1 socket_ok=1
    01:38:24Z STATE HEALTHY ... tmux_pid=5528 listeners=1 socket_ok=1
    01:43:26Z STATE BROKEN  ... tmux_pid=5528 listeners=0 socket_present=1 socket_ok=1
    01:43:26Z ERROR refusing to modify a mixed or ambiguous L-server state

The **node process died while its tmux pane survived**. Same `tmux_pid`
throughout, so the tmux server never went anywhere; only the thing
running inside it did. That is the state the supervisor classifies as
`BROKEN` (`STATE_RC=4`) and then **refuses to touch**:

    sessions=1  panes=1  listeners=0   -> "mixed or ambiguous"

`stale_socket_reclaim` does not cover it. That edge exists for the
opposite shape — a live tmux server whose *socket path* no longer reaches
it (plan 06 item 7.2). Here the socket is fine (`socket_ok=1`) and the
**listener** is what is missing, so the reclaim path declines and the
unit exits 1.

    systemd[1]: lserver-supervise.service: Failed with result 'exit-code'.

## Why this matters more than one red row

**The timer runs every 5 minutes and cannot repair this state.** Each
firing re-derives `BROKEN`, refuses, and exits 1 — so the box stays down
until a human intervenes, while the guard that exists to prevent exactly
that reports for duty on schedule and does nothing. This is the same
shape as the seven-hour half-recovery of 2026-09-16: *a timer that calls
a supervisor which still refuses to act is a timer that does nothing*
(`recipes.sh defend` says so in its own comment).

The distinguishing detail: on 09-16 the refusal was silent because the
unit exited **0**. Here it exits **1**, so `systemctl is-failed
lserver-supervise.service` would catch it — but nothing asks.

## The repair (manual, measured, idempotent)

Reproduced and fixed on c05 the same session after inducing the identical
shape. Removing the stale session converts `BROKEN` (a dead end) into
`ABSENT` (which the supervisor *does* handle):

    runuser -u bazhou -- tmux kill-session -t =lserver
    systemctl start lserver-supervise.service

Measured result:

    STATE ABSENT   ... sessions=0 panes=0 listeners=0 socket_ok=1
    CREATED session=lserver user=bazhou
    READY HEALTHY  ... sessions=1 panes=1 listeners=1 socket_ok=1

Do **not** `pkill -f <pattern>` over ssh to clear these: the pattern
matches the ssh session's own command line and kills the connection
(measured — rc 255 mid-repair). Kill by PID, or by tmux session name.

## Handover — this is plan 13's file, not plan 14's

`wam-lserver-tmux` is a provisioned artifact; plan 14 owns only the GATE
(`service-ready.sh`) and deliberately did not edit it. The durable fix
belongs upstream, and there are two candidates:

1. **Teach the supervisor the `listeners=0 under a live pane` edge**, the
   way `stale_socket_reclaim` taught it the stale-socket edge. The
   evidence that it is safe: `kill-session` + re-create is exactly what
   the supervisor does for `ABSENT`, and it is idempotent.
2. **Failing that, make the refusal loud.** A unit that fails every 5
   minutes forever is a monitoring signal nobody is reading.

Until then the GATE is the safety net: `LSERVER=BROKEN` plus
`COMPL=NOSTOP/DOWN` now makes this box impossible to call READY, which
before 2026-09-18 it was not (`COMPL` did not exist, and a bound port
alone graded green).
