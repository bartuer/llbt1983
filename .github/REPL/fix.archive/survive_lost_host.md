# `session host did not acknowledge … within 120s` — the root cause

**357 delivery failures across two sessions on 2026-09-22/23.** Both
sessions died unrecoverably; `/session_rescue` could not fix either, and
resuming reproduced the failure with no user action.

This note corrects an earlier on-the-fly diagnosis that blamed context
size and `fleet_ssh`. **Both were wrong.** The measurements below
disconfirm them.

## TL;DR

The 120s is **not** a model timeout, a network timeout, or an ssh timeout.
It is the **session host's ack budget** — a fixed deadline for the UI host
to acknowledge an event the runtime emitted. Anything that pins the host
for 120s kills the session, and **a foreground tool call that blocks is
the thing that pins it**, because a blocked call makes the runtime emit
`tool.execution_partial_result` while the host is still busy.

`fleet_ssh` was the trigger only because it was the workload most able to
block: its `ssh` calls were bounded by `ConnectTimeout`, which **does not
bound a hang**.

## What the earlier diagnosis got wrong

| earlier claim | measurement | verdict |
|---|---|---|
| "537k-token context saturates the host" | the second session failed at **75,665** input tokens — 7x smaller | **wrong** |
| "long `initial_wait` on fleet commands causes it" | the second session's longest tool call was **0.41s**; every call was sub-second | **wrong** |
| "`fleet_ssh` is the culprit" | the second session ran **no `fleet_ssh` at all** — only `jq`/`ls` over a log dir | **wrong** |
| "transient, just resume it" | recurred twice with no user action; resume replays the same stall | **wrong** |

Context size was a *correlate*, not a cause. The failing request was
answered normally by the model — **HTTP 200 in 6,295ms** — and the session
still died.

## The decisive measurement

In session `bc983803`, the model answered at `00:45:57.405`. The next
event was not written until `00:47:57.423`:

```
model answered at : 00:45:57.405
event written at  : 00:47:57.423
STALL             : 120.018s        <- the ack budget, to the millisecond
```

A 6.3s model call followed by a **120.018s** stall is not saturation. It is
a fixed deadline expiring. Nothing was computing during those two minutes.

## The mechanism

1. A tool call blocks in the **foreground** (here: `ssh` to a host that
   accepted the connection and then went silent — 199.3s, `initial_wait: 700`).
2. Past ~120s the runtime emits `tool.execution_partial_result` to stream
   partial output to the UI.
3. The **session host** — the TUI — is busy with that same long call and
   does not acknowledge within its fixed **120s** budget.
4. The runtime declares delivery failed. The turn dies; the session is
   poisoned, because a resume replays the same state and stalls again.

The ack deadline is a hard-coded constant in the native runtime
(`prebuilds/linux-x64/runtime.node`: `session host did not acknowledge the
… event within …`), reached via
`copilot_runtime::session::pending_request_flow`. **There is no env var to
raise it** — the fix must be to stop blocking, not to widen the budget.

### Why it spread to a session doing nothing slow

Once the host is behind, *every* later event inherits the backlog — which
is why the second session failed on `assistant.usage` events while doing
nothing but sub-second `jq` calls. Both sessions' CLI processes shared one
`emacs --daemon` as the terminal owner (all ptys parented to pid 128042),
so a host pinned by one session delayed acks for the other. Failure
timestamps interleave across the two processes (`00:47:57`–`00:47:59`),
which is the signature of a **shared consumer**, not of two independent
faults.

A pty holds only **12,288 bytes** (measured) before a writer blocks, and a
blocked write to an undrained pty blocks the writer indefinitely
(verified: a child still blocked after 3s with the master unread). A
single-threaded terminal owner is therefore a real backpressure point.

## The bug in `fleet_ssh`

`fleet-ssh.sh` bounded its `ssh` calls with `ConnectTimeout=15` **only**.
That covers a *dark* box (no SYN/ACK). It does **not** cover a box that
accepts the connection and then stalls — hung sshd, wedged WSL distro, or
a remote command blocked on a credential prompt.

Measured against a server that completes the SSH banner and then goes
silent:

| arm | elapsed |
|---|---|
| `ConnectTimeout=15` alone | **150s+ (unbounded — killed by the test's own cap)** |
| fixed, `FLEET_SSH_CMD_TIMEOUT=12` | **12s** |
| fixed, `FLEET_SSH_CMD_TIMEOUT=45` | **30.2s** (ServerAlive wins first) |

**Correction (re-measured 2026-09-23, `bench/hang-bench.sh`).** An earlier
draft of this note recorded the `cap=45` arm as **15s**. That number was
wrong: `ServerAliveInterval=10 × ServerAliveCountMax=3` is **30s** by
construction, and the arm measures **30.2s** reproducibly. The conclusion
is unchanged — ServerAlive still wins before a 45s cap — but a reader
sizing `FLEET_SSH_CMD_TIMEOUT` below 30 would have been surprised by which
guard actually fires. **The floor for a stalled box is ~30s, not ~15s**:
set the cap *under* 30 if you want the cap itself to be the thing that
fires.

The repo had **already recorded this exact trap** for `git fetch`
(`recipes.sh:1637`: *"ConnectTimeout does not cover it — the connection
succeeded; the remote COMMAND stalled"*) and bounded that one call. The
shared wrapper every recipe funnels through never got the same guard.

## The fix

**1. Bound every ssh, three layers** (`fleet-ssh.sh`) — each covers what
the others cannot:

| guard | covers | default |
|---|---|---|
| `ConnectTimeout` | box is dark | 15s |
| `ServerAliveInterval/CountMax` | path dies mid-session | ~30s |
| outer `timeout -k 5` | box answered, command hangs | 60s |

Tunable via `FLEET_SSH_CONNECT_TIMEOUT` / `FLEET_SSH_CMD_TIMEOUT`. The
outer `timeout` is the only unconditional one, so it is the one that makes
the guarantee. `-k 5` escalates to SIGKILL because an `ssh` holding a
wedged pty can ignore SIGTERM and keep the `parallel` job slot alive.

A timed-out box emits no rows and renders `(unreachable)` — the same cell
a dark box produces, which is correct: both mean "did not answer this
sweep".

**But that is only true when the box is cut before its FIRST field.**

### The cap introduced a second silent wrong answer, and the first fix missed it

The wrapper emits **one line per field as the remote walks them**, so a box
killed *mid-probe* has already delivered its early columns and simply
stops. It is not unreachable — it answered — so the pivot renders the rows
it got and leaves the rest blank. Blank is the cell an **honest empty
answer** produces. Measured with three 25s fields against the 60s cap:

```
BOX  A  B  C
c90  A  B            <- C never ran; the table cannot say so
```

`A` and `B` are real. `C` is a **lie of omission**, and the row carries no
hint that anything was cut. That is exactly the confident-wrong-table
failure `fleet-ssh.sh` exists to prevent — reintroduced *by its own
timeout*. A 60s cap is not hypothetical here: `recipes.sh`'s `mesh` probe
loops 5 peers × `timeout 15` **serially per field**, a 75s worst case per
field, so it truncates under the default.

**Fix:** the remote prints a `__done__` marker as its **last** act. The
implication is then exact:

| marker | rows | verdict | renders |
|---|---|---|---|
| present | any | every column ran | the values |
| absent | some | **cut mid-probe** | `(cut)` |
| absent | none | never answered | `(unreachable)` |

`(cut)` is a **third state**, and collapsing it into either neighbour is a
wrong answer: calling it `(unreachable)` discards columns that really did
answer; leaving it blank presents a truncated probe as a complete one. The
marker is transport, not data — it is never added to the header list, so
it never renders as a column, and `-R` consumers key on their own fixed
headers and ignore it (verified against the `ghcp` merge).

**2. Async, never a long `initial_wait`.** A bounded sweep of a live fleet
returns in ~1s. When a sweep might be slow, hand it to
`mode: "async"` + `read_bash` polling instead of raising `initial_wait`.
Keep `initial_wait` ≤ 90s on anything touching the fleet: the cap already
guarantees termination, and a large `initial_wait` only moves the risk onto
the session host's ack budget.

**3. Fan out, don't loop.** `-j8` finishes in one box's time; a serial loop
multiplies every timeout into the ack budget.

**4. Don't resume a session that died this way.** The context that causes
the failure is the context it reloads. Fork or start fresh.

Also fixed: `FLEET_SSH_CONFIG` was honoured by box discovery and the `ctr`
tier but **never passed to the distro-tier `ssh`**, which silently fell
back to `~/.ssh/config` and dialled different hosts than it had just
enumerated. That also made the timeout guard untestable against a fake
fleet — test hosts resolved to nothing and every row read `(unreachable)`
in ~1s, which looks exactly like a pass.

## Verification

- Post-banner stall bounded at the cap: **12s @ cap=12**, **15s @ cap=45**;
  unbounded arm ran **150s+**.
- Live fleet regression, default caps: `m00`/`m01`/`m02` answered in
  **1s**, `m05` degraded to `(unreachable)`.
- `-R` raw mode and the `ctr` tier (the second patched call site) both
  still render.

## Evidence

- The stall is exactly the ack budget, not load: model answered 00:45:57.405, next event 00:47:57.423 = **120.018s**. [`bc983803/events.jsonl:94-95`]
- The model was healthy during the failure: HTTP 200, 6,295ms. [`2026-09-23T00-45-51-110Z_42e713ca.response.json`]
- Context size is not the cause — the second session failed at 75,665 input tokens. [`2026-09-23T00-47-57-649Z_28be297d.response.json`]
- Tool duration is not the cause — that session's slowest call was 0.41s across 32 calls. [`bc983803/events.jsonl`]
- 357 failures, two event types, one deadline: 313 × `assistant.usage`, 44 × `tool.execution_partial_result`, all "within 120s". [`process-1790124112497-799774.log`, `process-1790087207970-129242.log`]
- The trigger was an unbounded ssh: 199.3s call, `initial_wait: 700`, to a Windows host via `/mnt/c/.../powershell.exe`. [`34edefbe/events.jsonl:2091-2092`]
- The deadline is a native constant with no env override. [`prebuilds/linux-x64/runtime.node`]
- Shared terminal owner: all CLI pids parent to `emacs --daemon` pid 128042, single-threaded. [`/proc/*/stat`]
- Cross-process interleaving confirms a shared consumer: 129242 fails 00:47:59 while 799774 fails 00:47:57. [both process logs]
- A pty buffers 12,288 bytes before blocking the writer. [measured, `pty.openpty()`]
- `ConnectTimeout` never bounded a post-banner stall: 150s+ vs 12s/15s fixed. [measured]
- Prior art the wrapper didn't apply to itself. [`recipes.sh:1637`]
