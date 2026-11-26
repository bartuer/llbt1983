# `wwwrootsdx-mcp status` says HEALTHY with no service running

Found 2026-09-12 while measuring the SERVICE stage finish line
(:11434 and :47390, each in an attachable tmux pane).

## The measurement that started it

`ss -lnt` on all four boxes shows **no listener on 47390**, while
`./bin/wwwrootsdx-mcp status` reports:

    HEALTHY session=wwwrootsdx-mcp pane_pid=398336 pts=/dev/pts/5

Both statements are true at once, so one of them is not evidence.

## Root cause — the bundle predates the service entry point

`archive/wwwrootsdx.tar.gz` contains **zero** `service-main.js`, while its
own `bin/wwwrootsdx-mcp:51` resolves:

    SERVICE_ENTRY=${WWWROOTSDX_SERVICE_ENTRY:-$REPO_ROOT/service/dist/src/service-main.js}

Reproduced on c01: the file is absent, the only socket under
`~/.local/state/wwwrootsdx/` is `tmux.sock` (no MCP socket at all), and
`status` still prints HEALTHY.

Upstream (`/workspace/research/wwwrootsdx`, commit 9e65d88) names it:

> THE SERVICE ENTRY POINT DID NOT EXIST: bin/wwwrootsdx-mcp:51 had always
> pointed at service/dist/src/service-main.js and nothing had ever created it.

## Why the check could not fail

`status` inspected the tmux **pane** and never the socket — and a pane
outlives the process it was created to run. So "tmux has a pane" and "the
service answers" came apart silently. Upstream's own words:

> A false green on the ONE command an operator uses to decide "is it up"
> is worse than no command.

Upstream already fixed this (`BROKEN no-socket (pane alive, <path> absent
— did the service exit?)`). **Our bundle is older than that fix**, so our
copy still lies.

## Consequence for this plan

Every `MCP=HEALTHY` line previously recorded in plan 01 was read off the
liar and is unsound. They are not evidence of a running mcp and must be
re-measured after the bundle is rebuilt.

## How TCP is actually enabled

    WWWROOTSDX_MCP_TCP_PORT=47390

There is **no default port** — absent, empty, `0`, and out-of-range all
mean DO NOT LISTEN. That opt-in is what makes the no-auth ruling safe:
the bind is `127.0.0.1` with no parameter to override the host. `47390`
is a worked example from a measurement, not a constant; it appears
nowhere in the code, and nothing reserves it.

## The general rule

This is the same failure as `tmux attach -t lserver` being empty while
`/health` answered: **a liveness check that reads a container (pane,
session, port) instead of the artifact (socket, pane content) cannot
distinguish healthy from dying.** Assert the thing the service produces.

## Postscript — the new bundle works; a STALE PANE made it look broken

After delivering the rebuilt bundle, `status` on c04 still said:

    BROKEN no-socket (pane alive, .../mcp.sock absent -- did the service exit?)

while the pane showed `Cannot find module '.../service-main.js'` and
`requireStack: []`. But `ls` found that exact file present.

Both facts were true. The **pane was left over from the previous bundle**:
`service-up.sh` re-unpacks the tree but does not restart a service whose
tmux session already exists, so the pane still held the OLD run's crash
text. The error was a historical record, not a live failure.

`stop` + `start` resolved it on all four boxes:

    HEALTHY ... sock=/home/bazhou/.local/state/wwwrootsdx/mcp.sock

Note the new `status` cites the **socket path** it verified. That is the
whole difference from the version that lied: the old one reported HEALTHY
from pane liveness alone.

**The trap to carry forward:** a tmux pane is an append-only log, so error
text in it may predate the artifact you are testing. `requireStack: []`
naming a file that demonstrably exists is the tell — cross-check the pane's
claim against the filesystem before believing it, and restart the service
after replacing its code.
