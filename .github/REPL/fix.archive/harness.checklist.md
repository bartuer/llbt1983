# HARNESS (stage 3) — the readiness checklist

MEASURED 2026-09-18. Gate: `bin/harness-ready.sh`. Plan: `07.harness.e2e.org.txt`.
Execution plans: **15.harness.provision** / **16.harness.repair**.

**What stage 3 owns**: the container tier, and ONE add-up request that
traverses the whole chain and comes back **right**:

```
wwwrootsdx-mcp  ->  api-server  ->  lserver
(distro, :47390)    (container, :6010)  (distro, :11434)
```

Stage 3 is the only rung whose state is **destroyed by a normal
operation**: `docker rm -f` loses every container-layer fact. That is why
this stage needs a repair plan at least as much as a provisioning one.

## The gate as shipped

```
BOX  H1_CTR  IMAGE  P2222  H2_API  H3_EMACS  VERDICT
```
exit **0** ready · **1** a gap · **3** stage 1/2 not green ("cannot tell").

## The facts

**13 facts.**  Same four columns, with SURVIVES carrying the two events
this tier must withstand — a reboot and a `docker rm -f`.  The second is
the one that matters here: it is a NORMAL operation, not an incident, and
it destroys every container-layer fact.

| # | fact | SCRIPT (provisions) | QUERY (one fleet_ssh line) | SURVIVES | REPAIR |
|---|------|---------------------|---------------------------|----------|--------|
| H1 | `officeagent:devlatest` image present, **not stale** | `harness-h1.sh` (builds from source) | partly¹ | reboot yes · rm -f yes (image layer) | rebuild |
| H2 | container `officeagent-dev` running | `container-up.sh` | yes | reboot container yes² · rm -f n/a | `--restart unless-stopped` |
| H3 | :2222 answers an **sshd BANNER**, not just a listener | `harness-h1.sh:56` | **no**³ | reboot yes · rm -f no | same |
| H4 | api-server `/health` → `status:healthy` on :6010 | image entrypoint | **weak**⁴ | reboot yes · rm -f yes | — |
| H5 | api-server in its OWN tmux session (G1) | `container-tmux.sh` | **no**⁵ | reboot no · rm -f **no** | — |
| H6 | container DNS resolves (inherit the distro's resolver) | `container-up.sh` stage 4b | yes | reboot yes · rm -f no | same |
| H7 | emacs INSIDE the container | `container-emacs.sh` | **no**⁶ | reboot no · rm -f **no** | idempotent re-run |
| H8 | git identity + fleet credential helper in the container | plan 07 6.2/6.3 | yes | reboot no · rm -f **no** | provisioner |
| H9 | HOP A distro→:6010 | — | yes | reboot — · rm -f — | — |
| H10 | HOP B container→`host.docker.internal:11434` | — | yes | reboot — · rm -f — | — |
| H11 | HOP C distro→:47390 (+ the tmux half) | stage 2 | yes | reboot yes · rm -f n/a | stage 2 |
| H12 | WV2 pinned to **149**, EdgeUpdate locked | `pin-wv2-149.ps1` | **not in the gate**⁷ | reboot yes · rm -f n/a | same |
| H13 | the e2e add-up returns the **right answer** | — | **no**⁸ | reboot — · rm -f — | — |

¹ `IMAGE` greps the repository name, so it also matches
`officeagent-codeexec` and **cannot tell stale from current**.
² `--restart unless-stopped` returns the CONTAINER but with the image's
bare node and no tmux — H5/H7/H8 absent.
³ the gate uses `ss -lnt | grep ':2222 '`; docker-proxy binds :2222 the
moment the container is created, with no sshd behind it.
⁴ the gate's passing pattern `[1-9]*` matches **404, 500, 502, 503**.
⁵ the gate asks `curl localhost:6010`, never the tmux session.
⁶ `H3_EMACS` measures the **DISTRO** emacs; the file itself warns not to
read one as evidence for the other.
⁷ `harness-ready.sh` has no H4/Excel column at all.
⁸ 3.1's `:test_tool:` is still blank.

## What `docker rm -f` destroys — the repair list

**Survives** (image layer): `/bin/entry`, `/app/officepy`, api-server itself.
**Destroyed** (container layer), and what re-applies each:

| lost | re-applied by |
|------|---------------|
| emacs in the container | `bin/container-emacs.sh` (idempotent; **nothing calls it**) |
| tmux + the api-server session | `bin/container-tmux.sh` |
| git identity + credential helper | plan 07 item 6.3's provisioner half |
| DNS repair | `container-up.sh` stage 4b |
| sshd on :2222 | `container-up.sh` |
| **`/root/.ssh/` — the container's ssh IDENTITY** | **NOTHING** (plan 15 item 4.1) |

:trap: **THE LAST ROW WAS MISSING UNTIL 2026-09-19, AND A LOSS TABLE WITH
A MISSING ROW READS EXACTLY LIKE A HEALTHY ONE.** `/root/.ssh/{config,
nx.rsa}` is container-layer state: MEASURED, it is **not in the image**
(`docker run --rm ... test -f /root/.ssh/config` -> NO) and **not a mount**
(Mounts = `/workspace` only). So `docker rm -f` loses the container's
ability to `ssh host` at all, silently.

`container-up.sh` stage 5 *looks* like the re-applier and is not: its guard
requires `/root/.ssh/mesh` on the distro, which is **absent on 5/5**, so the
stage has never run. Worse, if it ever fires it writes `Port 2222`
(the container's own sshd), `IdentityFile /root/.ssh/mesh` (a key that never
shipped — `fleet.py` carries this same correction twice), and uses `>`,
which would clobber `Host github`. Dormant, not harmless.

:hard-rule: **COLD START IS THE NORMAL STATE, NOT THE EXCEPTION.** A smoke
that only ever passes on a warm container is not evidence the box comes
back after a reboot. That is why G4 exists.

## The gaps this checklist exists to close

1. **NOTHING STARTS THE CONTAINER TIER AT BOOT.** There is no
   `container-up.service`/`.timer` and no boot hook references it. The
   distro's two services both got timers after a real restart exposed
   this; the container tier never did. **After a reboot someone must run
   `container-up.sh` by hand.**
2. **The `dockerd?` third state is UNREACHABLE** — `harness-ready.sh:84-86`
   captures **`wc`'s** exit status, not `docker ps`'s, so "cannot tell"
   can essentially never be emitted; and `:129` maps it to `NO` anyway.
   The header's carefully-argued three-state rule does not exist at
   runtime.
3. **`H2_API` accepts any non-zero HTTP code** — a 503 from a crashed
   api-server reads READY, which is weaker than the plan's own rule for
   3.1 ("do not accept HTTP 200 as the pass condition").
4. **`P2222` is a listener check** — the exact false-green that was
   removed from `harness-h1.sh` and **never back-ported to the verdict
   path**. The gate can print `P2222=up … READY` on a container whose
   `pgrep sshd` is 0.
5. **`container-emacs.sh` has no caller** — only a comment references it.
6. **No H4/Excel column** — the Windows tier is entirely outside the gate,
   so `pin-wv2-149.ps1 -CheckOnly` (the R-WV2149 per-box verdict) is not
   reachable from stage 3.
7. **exit-3 precedence** — on a mixed fleet (one GAP + one cannot-tell)
   the run exits 1 and "cannot tell" is silently downgraded to "not
   ready", the wrong-layer accusation the ladder exists to prevent.
8. **No end-to-end script for the 149 payload on a NEW box** — the
   working route was a driver-side clone + `fleet-fanout.sh` tree push,
   scripted nowhere in `bin/`.

## The one genuinely open question (plan 07 item 3.1)

Container→lserver is **proven**: `17+25` → `"42"` on 5/5,
`finish_reason=stop`. The FIRST link cannot run headless — the
api-server's LLM route is **:6011** (`ANTHROPIC_BASE_URL=http://localhost:6011/`,
from its own `/health/env`) and returns `{"error":"No WebSocket client
connected"}`. That port expects the **Excel add-in on a websocket**, and
curl cannot be one.

Two routes, both narrow: drive :6011 with a real ws client in the
container, or drive the Excel tier the way Phase 5's CDP work does. This
must be decided before G3 can close.
