# Standing the service stage back up on the pullable L-server bundle

MEASURED 2026-09-13 on c02, bundle sha `888e2948`, commit `4bef9c51`
(the artifact `lserver-pullable-bundle.md` documents).

Final state — everything a script can do is done:

```
LSERVER_DIR=lserver/L-server
LSERVER_INSTALL=ok
LSERVER_LAUNCH=l-server-tmux
LSERVER={"status":"ok","port":11434}
LSERVER_TMUX=STATE HEALTHY panes=1 listeners=1
COMPLETION=NEEDS_HUMAN_LOGON:TOKEN_WSL_WAM_BRIDGE_FAILED … platform_broker_error
MCP=HEALTHY
```

## The repack changed the layout AND the entry point

Both would have failed silently:

- the service is at `lserver/L-server/`, not `lserver/` — the bundle
  ships the WHOLE REPO now (`.git` + `.github` + `L-server/`);
- the launcher is **`bin/l-server-tmux`**, NOT `dev.sh`. `dev.sh` still
  exists, so a "find dev.sh" probe finds one and runs a SECOND supervisor
  competing with the bundle's own.

A hardcoded `$WS/lserver/dev.sh` does not error — it falls through to the
`node dist/server.js` branch that item 9.9 already measured as fatal
(answers `/health` for seconds, then exits with the tmux session).

:hard-rule: **when a bundle ships its own supervisor, use it.** It owns
the install/start/status contract and the pane layout. Hand-rolled
`send-keys` beside it is a second supervisor, not a fallback.

## Four failures, each exiting 0 and blaming the next step

**1. `install` is root's, `start` is the human's.** The stage's own thesis
— stages differ by PRINCIPAL — applies *within* the stage. Running the
installer as the human logged "Root is required to install the tmux
service" and installed nothing; the only visible symptom was the NEXT
command: `/usr/local/sbin/wam-lserver-tmux: command not found`.

**2. The installer needs an existing `command =` under `[boot]`, and
exits 0 without one.** `bash -x` showed its awk ending
`if (replacements != 1) exit 42`. On a `wsl.conf` carrying `[boot]` with
only `systemd=true`, the rewrite fails, the EXIT trap deletes every
staged temp file, and the script returns **0 with an empty log**. Seed
the line first (idempotent, backed up once).

**3. Re-extracting under a running service JAMS the supervisor.** The
stage does `rm -rf $WS/$b` then re-unpacks. Afterwards:
`STATE BROKEN … restart_rc=4`, "refusing to modify a mixed or ambiguous
L-server state" — a *deliberate* refusal, so `start` alone is a no-op
forever. Kill the session first, then `start` returns `READY HEALTHY`.

**4. The tmux assert asked the wrong socket.** The installer renders
`SERVICE_USER=root`, so the session lives on ROOT's tmux socket.
`su -l bazhou -c "tmux ls"` correctly reported "no server running" — a
false `not-attachable-or-empty` while `l-server-tmux status` said
`STATE HEALTHY sessions=1 panes=1 listeners=1`. Ask the SUPERVISOR when
one is installed.

## :trap: the pane's scrollback is not the current state

After failure 3 the pane showed `MODULE_NOT_FOUND` for
`tsx/dist/preflight.cjs`. That is a **red herring**: `node_modules` was
intact (160 entries) and `preflight.cjs` present. The trace was stale
output from the instant the files vanished under the running process.

**Read the supervisor's `STATE`, not the pane's history.** Same family as
the earlier lesson that a pane is not a process.

## :trap: scp exits non-obviously and leaves a PLAUSIBLE partial file

Delivering the 95 MB bundle:

```
client_loop: send disconnect: Broken pipe
```

left `/tmp/lserver.tar.gz` at **70,241,280 bytes** with a wrong sha — a
file that unpacks into a plausible partial tree. Worse, the first attempt
silently left the OLD 26.8 MB bundle in place (`scp … && echo` short-
circuits, so the missing size line was the only hint).

`rsync -a --partial --inplace --timeout=120` resumed from 70 MB and
verified byte-exact. Use rsync for anything big enough to fail.

:trap: **`/workspace` is shared between a CONTAINER and ITS DISTRO, not
between boxes.** I asserted the wrong boundary earlier this session;
`ls /workspace/research/cluster/archive/` on c02 is "No such file".
Cross-box transport is the network, always.

## The api-server could not name its host

c02's api-server was already `STATE=HEALTHY` with `/health` 200 — but:

```
from inside officeagent-dev:
  curl http://172.17.0.1:11434/health         -> {"status":"ok"}
  curl http://host.docker.internal:11434/...  -> does not resolve
```

The image ships no such entry and Docker on Linux adds none.
`container-up.sh` stage 5 already worked around this *for SSH* by reading
the bridge gateway — which is exactly what **hid** the gap: anything in
the app naming `host.docker.internal` (the conventional host address, and
what prg's own docs use for the `:11434` proxy) still failed, and failed
as a **DNS error** rather than as "L-server is down".

Fixed in two halves, because `--add-host` only applies at `docker run`:

1. `--add-host=host.docker.internal:host-gateway` for new containers;
2. seed `/etc/hosts` in place for containers that already exist —
   re-creating one costs the running api-server, so the repair must not
   require it.

`HOST_GATEWAY` is now emitted so the mapping is visible in stage output.

## What remains: one interactive logon, once per box

`COMPLETION=NEEDS_HUMAN_LOGON` is the honest end of the automated path.
L-server acquires its token through the Windows WAM broker; with no
cached account or consent the first request opens the Windows **account
picker on the box's desktop**, which nothing over ssh or in tmux can
answer.

Why it must be NAMED rather than retried: the state is indistinguishable
from a broken install — port up, `/health` ok, `/v1/models` ok, only the
completion failing. Measured 4/4 earlier with
`TOKEN_WSL_WAM_BRIDGE_FAILED` (WAM `0x80070520`, "no such logon session")
while both cheap probes were green.

Tracked as plan item **3.36d** with an `:interrupt:`. Scope is once per
BOX, not per run — the token cache persists, so do not stop the autopilot
for a box already at `COMPLETION=ok`.

## Unnecessary bundle weight (raised, not yet acted on)

`archive/lserver.tar.gz` is 95 MB, and **47 MB of it looks droppable**:

| item | compressed | note |
|---|---|---|
| `runtime/windows-node/node.exe` | 34.2 MB | Windows node is ALREADY on all four boxes (measured v24.20.0 / v24.21.0) |
| `.github/REPL/fix.archive/` | 12.7 MB | two beautified VS Code `extension.js` dumps + `vision_matches.txt` |

The `.git` history is only 12.2 MB by comparison — the thing 3.20 worried
about is not what makes this bundle big.
