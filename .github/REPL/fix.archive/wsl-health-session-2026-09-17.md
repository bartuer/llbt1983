# WSL health: what one session established, and what it got wrong

**2026-09-16/17.** A single session went from "c01 crashes but recovers
without services" to a fleet that repairs itself unattended — and
falsified three of its own conclusions on the way. This is the short
version; the deep dives are linked per section.

## The arc, in the user's own framing

Two goals, named by the user and deliberately kept apart, because
conflating them is how the prior session spent its time on the trigger and
shipped no repair:

| goal | question | status |
|------|----------|--------|
| **CRASH** | why is the VM/service interrupted at all? | **open** — narrowed, not named |
| **RECOVER** | when it happens, does everything come back with no human? | **closed, proven in production** |

## What was actually broken (RECOVER)

Not a crash. A **supervisor whose only response to damage was to refuse**.

`service_state()` had three outcomes and only two led anywhere: `ABSENT`
created the session, `HEALTHY` exited 0, and `BROKEN` — *anything else,
including a live service whose session is unreachable* — called `fail`.
`/etc/wsl.conf`'s `[boot] command` runs that same script, so the box's
only recovery path refused to act. Five boxes sat that way for **seven
hours** with no alarm.

Full write-up: [`wsl-half-recovery-deadlock.md`](wsl-half-recovery-deadlock.md).

### The fix, in four parts

| part | what |
|------|------|
| `stale_socket_reclaim()` | gives BROKEN one edge back, for the one shape that is provably ours |
| `ensure_socket_dir()` | repairs a root-owned `/tmp/tmux-<uid>` before any state decision |
| `lserver-supervise.timer` | re-runs the supervisor every 5 min, so a boot-time failure is not terminal |
| `wwwrootsdx-mcp.timer` | starts `:47390`, which had **no** boot path at all |

Plus `bin/service-ready.sh`: the gate could not go red on this shape
(`[ -n "$s" ]` graded that the probe *spoke*, not what it *said*), so a
half-recovered box reported `READY`, exit 0.

## Three things this session concluded and then disproved

**1. The inode test was wrong, and it shipped.** The plan specified
"live socket inode ≠ on-disk inode" as the repair gate. `ss` reports the
*socket* inode, `stat -c %i` the *filesystem* inode; they never match,
healthy or not (measured on a healthy socket: `12059` vs `1445811`). That
predicate kills healthy servers. It passed three test arms because all
three ran against the broken state, where an absent path satisfies any
mismatch test. **A predicate tested only against the failure cannot be
distinguished from one that is always true.** Caught by adding a
healthy-box arm.

**2. "Root-owned dir at boot" is not the whole account.** After a real VM
restart the socket dir came back `root:root 0755` and tmux refuses a dir it
does not own — a complete explanation, and the trap then caught a
*spontaneous* socket loss at `02:35:41Z` on a box with **unbroken uptime**
(no reboot, no OOM, `/tmp` 1% full). Something also removes the path on a
running system. G6 got *more* open, not less.

**3. The trap itself was half-broken and its log looked healthy.**
`inotifywait`'s `%e` is UPPERCASE (`DELETE`); the case pattern matched
`*delete*`. For the one event it existed to capture it logged a bare line
with **no process table and no journal** — the event count looked fine and
the payload was empty exactly where it mattered.

## The measurement that mattered most

Every acceptance until 02:35 was a failure *I induced* or a restart *I
ran*. Then one arrived on its own:

```
02:32:05Z STATE HEALTHY   tmux_pid=1248 listeners=1
02:35:41Z DELETE default                          <- inotify trap
02:36:02Z STATE BROKEN    sessions=0  listeners=1
02:36:02Z RECLAIM ... pids=1248,
02:36:09Z READY HEALTHY   tmux_pid=7323
```

**Four seconds, no human.** That is the acceptance, met by the real event
rather than a simulation of it.

## Traps worth carrying forward

- **`KillMode=control-group` made the retry timer destructive.** The
  supervisor reported `READY HEALTHY`, systemd reaped the cgroup and killed
  the tmux server it had just created — socket file present, no listener,
  `:11434` at 0, unit exit **0**. `KillMode=process` is load-bearing. The
  `[boot]` hook never had this bug because it is not a unit: porting a
  working command into systemd changes its process lifetime.
- **`pgrep -x tmux` matches nothing** (comm is `tmux: server`), and the
  obvious repair `pgrep -f tmux` is *worse* — it also matches the
  wwwrootsdx server, so a reclaim would kill a healthy unrelated service.
  Derive the pid from the socket.
- **`BOOT_RC 267009` is healthy, not an error.** `0x41301` =
  `SCHED_S_TASK_RUNNING`; the action ends in `exec sleep infinity` so it
  never reports an exit code. `3221225786` (`STATUS_CONTROL_C_EXIT`) is the
  one that means "killed", and its `State` reads `Ready`, which looks fine.
- **`BOOT_RC` is a proxy for the task, not the VM** — measured `VMWP=0`
  while the task reported `Running`.
- **`is-active` ≠ `is-enabled`.** A guard active-but-not-enabled is armed
  until the next reboot and silently absent after it.

## The recipe this produced

`recipes.sh defend` — the sweep run twice in one session, which is the bar.
It answers the question `service` cannot:

```
service   is it up RIGHT NOW?
defend    when it dies, does it come BACK — with nobody watching?
```

Five layers across two tiers, with `is-active` **and** `is-enabled`
columns, the presence of the two repair functions, `KillMode`, and the
Windows-tier VM starter beside `VMWP` so its false green cannot hide.

## Where the fix lives

Three upstreams, because a per-box fix expires at the next reprovision and
the bundle is a *release artifact*:

1. the five live boxes — `/usr/local/sbin/wam-lserver-tmux`
2. `archive/lserver.tar.gz` — what `service-provision.sh` installs
3. **ADO `MSRADKI/Excel/wam`** — the real source; upstream has since taken
   it as `c414efb Recover L-server tmux after WSL restart`

Driver doc for upstream, with a 3-commit `git apply --3way` series:
`/mnt/c/wam/.github/REPL/fix.archive/lserver-tmux-half-recovery-after-wsl-restart.md`.

## Still open

The crash trigger. `auditctl` cannot run on this kernel (no audit
subsystem), so an inotify trap is armed on all five boxes
(`/var/log/tmux-sock-watch.log`) with an honest limit: **inotify reports
the event, not the culprit's pid** — the exact gap audit would have closed.
Plan 06 Phase 7 items 7.1 (trap) and 7.3 (deferred: moving the socket would
blind the trap) carry it.
