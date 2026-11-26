# The half-recovery: a supervisor whose only response to damage is to refuse

**2026-09-16.** After a WSL interruption the fleet comes back with `ssh`
working and **no services attachable** — while `:11434` and `:47390` are
both UP. This doc records the measured chain, because the shape is a trap:
every port-level probe is GREEN and the box is still unusable.

## Symptom — the table that started it

```
$ recipes.sh service                     # -t u, the human tier
BOX  LSERVER  P11434  MCP   P47390
c01  0        ok      sock  LISTEN
c02  0        ok      sock  LISTEN
c03  0        ok      sock  LISTEN
c04  0        ok      sock  LISTEN
c05  0        ok      sock  LISTEN
```

`LSERVER=0` is the pane line count. Zero lines, on all five, while the
port it is supposed to be serving answers `ok`. Asking as root (`-t wsl`)
gives the same zero — so this is **not** the "wrong principal" trap that
plan 06's Main Loop warns about. Both tiers agree: no session.

## The chain, measured

**1. The service is genuinely alive and healthy.**

```
$ ss -lntp | grep 11434
users:(("MainThread",pid=472,fd=51))
$ ps -o user= -p 472
bazhou
```

**2. Its tmux server is ALSO alive** — walk the ancestry to pid 1:

```
472  464  bazhou  pts/0  node ... src/server.ts
464  397  bazhou  pts/0  node ... tsx
397  395  bazhou  pts/0  node .bin/tsx --watch=./src src/server.ts
395  173  bazhou  pts/0  sh -c 'tsx' --watch=./src src/server.ts
173  172  bazhou  pts/0  npm exec tsx ...
172  131  bazhou  pts/0  bash dev.sh
131   78  bazhou  pts/0  bash dev.sh
 78   77  bazhou  pts/0  -bash
 77    1  bazhou  ?      tmux new-session -d -s lserver     <-- ALIVE, ppid 1
```

**3. But its rendezvous socket is gone.** The server still holds a
listening unix socket; the *path* clients dial no longer points at it:

```
$ ss -xlp | grep tmux-1000
u_str LISTEN /tmp/tmux-1000/default  inode 560694  users:(("tmux: server",pid=77,fd=6))
$ stat -c %i /tmp/tmux-1000/default
103                                   <-- DIFFERENT INODE (c01)
$ sudo -u bazhou tmux ls
no server running on /tmp/tmux-1000/default
```

Fleet-wide, the same split — c01 has a *replacement* file at the path,
c02–c05 have **no file at all** while their servers still listen:

```
BOX  DISK_INO  LIVE_INO  SRV_PID  SRV_START
c01  103       560694    77       Sep 16 16:23:18
c02  NOFILE    608355    74       Sep 16 16:23:21
c03  NOFILE    1447221   77       Sep 16 16:28:30
c04  NOFILE    386545    74       Sep 16 16:28:33
c05  NOFILE    372792    47       Sep 16 16:28:36
```

**This is the whole failure.** A live tmux server that nobody can reach:
the process tree is intact, the port is served, and every client —
supervisor, probe, human — is told "no server running".

## ROOT CAUSE OF THE HALF-RECOVERY: the supervisor refuses to repair

`/etc/wsl.conf` runs the supervisor at every VM boot, on all five boxes:

```
[boot]
command = /usr/local/sbin/wam-lserver-tmux
systemd=true
```

So the user's expectation — *"wsl start should have lserver/wwwrootsdx
reboot"* — is **correctly wired**. It runs. It just cannot act. Its state
machine has three outcomes and only two of them do anything
(`/usr/local/sbin/wam-lserver-tmux`, `service_state()` + main):

| state   | test                                        | rc | action                     |
|---------|---------------------------------------------|----|----------------------------|
| ABSENT  | `sessions=0 AND listeners=0`                | 3  | **creates the session** ✅ |
| HEALTHY | `sessions=1 AND panes=1 AND listeners=1 …`  | 0  | exits 0 ✅                 |
| BROKEN  | anything else — **incl. `sessions=0, listeners=1`** | 4 | `fail` ❌ |

```bash
if [[ $STATE_RC -eq 4 ]]; then
  fail "refusing to modify a mixed or ambiguous L-server state"
fi
```

Our state is exactly `sessions=0, listeners=1` — neither ABSENT nor
HEALTHY. **There is no edge from BROKEN back to HEALTHY.** Reproduced
live, deterministically, on c01:

```
$ /usr/local/sbin/wam-lserver-tmux
STATE BROKEN config=/etc/wam-lserver-tmux.conf sessions=0 panes=0 \
  pane_id=none pane_tty=none tmux_pid=none listeners=1 \
  socket_present=1 socket_ok=1 restart_rc=4 restart_tty=none
ERROR refusing to modify a mixed or ambiguous L-server state
RC=1
```

The fleet's own logs show it happened to every box within six minutes:

```
BOX  WAM_LAST              WAM_STATE
c01  2026-09-16T16:23:49Z  BROKEN
c02  2026-09-16T16:23:53Z  BROKEN
c03  2026-09-16T16:29:02Z  BROKEN
c04  2026-09-16T16:29:05Z  BROKEN
c05  2026-09-16T16:29:08Z  BROKEN
```

A second refusal sits one branch further down, for the same shape:

```bash
if ss -H -ltn "( sport = :$PORT )" | grep -q .; then
  fail "port $PORT is occupied without tmux session $SESSION"
fi
```

**The refusal is defensible in isolation and wrong as a system.** Refusing
to clobber an ambiguous state is right for a hand-run admin tool. As the
*boot-time recovery path* it guarantees that any box which lands in the
ambiguous state stays there until a human intervenes — which is precisely
the reported symptom. Nothing retries, nothing escalates, and the failure
is logged only inside the distro where nobody is looking.

## Why helix never shows this

Not luck, and worth copying rather than envying:

```
helix:  uptime 5 days 22 hours  (since 2026-09-11 01:38)
        lserver: 1 windows (created Thu Sep 10 09:50:49 2026) (ATTACHED)
        /tmp/tmux-1001/default  intact since Sep 10 09:50
```

helix has **not been interrupted since the session was created**, so its
socket has never been through the loss event, and its session carries an
**attached client**. The fleet boxes' sessions are all detached. helix is
not immune — it is untested. Do not "fix" helix; it is the control.

## NOT established: what deletes the socket, and what causes the crash

Recorded as gaps, not filled with a plausible story:

- **The socket deleter is unidentified.** `systemd-tmpfiles` is the
  obvious suspect and the measurement does **not** support it:
  `/usr/lib/tmpfiles.d/tmp.conf` carries `q /tmp 1777 root root 10d`, a
  **10-day** age threshold, while these sockets are hours old. Last clean
  ran 16:38, after the 16:23–16:29 breakage. Suspect, unproven.
- **c01 has a replacement file** (ino 103, mtime 23:36) where c02–c05 have
  none. Something recreated a socket at that path. Not identified;
  verified it is *not* `tmux ls` (ran it twice, inode unchanged).
- **The crash trigger itself is still open** — see
  `wsl_shutdown_task.md`, which rules out any scheduled task and leaves
  `1ESDevBoxHibernationDelayAgent` as the unconfirmed candidate. Distro
  uptimes are **staggered**, not simultaneous (13h19m / 19h59m / 19h59m /
  15h24m / 15h11m), which argues against one coordinated fleet-wide event.

## The measurement that would settle the deleter

Do this BEFORE hardening, so the fix is aimed at a known cause:

```bash
# audit unlink/unlinkat on the socket dir, then read the culprit back
auditctl -w /tmp/tmux-1000 -p wa -k tmuxsock
ausearch -k tmuxsock -i | tail -40
```

## Two other facts found on the way, neither the cause

- **`linger` drift**: `bazhou` has linger enabled on **c04/c05 only**
  (`loginctl show-user bazhou -p Linger` → c01–c03 have no user at all).
  Real drift, worth fixing for its own sake, but **not** this cause — all
  five boxes show the identical symptom regardless.
- **No systemd unit supervises lserver or wwwrootsdx on any box**
  (`systemctl is-enabled lserver-tmux` → `not-found` 5/5; zero matching
  units). The `[boot] command` hook is the only supervision, and it is
  one-shot: it runs once per VM boot, and when it fails nothing re-runs it.


---

# FIXED 2026-09-17 — and two of this doc's own claims were WRONG

Plan 06 Phase 7 executed. GOAL-2 (recover) is closed; GOAL-1 (crash
trigger) is still open with a trap armed. Fleet went `LSERVER 0 -> 18/19`
on 5/5 and `bin/service-ready.sh c01..c05` is READY 5/5.

## :*** THE INODE TEST THIS DOC PROPOSED IS WRONG. ***

Above, this doc diagnosed the failure as "live socket inode != on-disk
inode" and proposed that comparison as the repair gate. **That comparison
is meaningless.** `ss` reports the SOCKET inode; `stat -c %i` reports the
FILESYSTEM inode of the directory entry. They are different namespaces and
they NEVER match — on a healthy server either.

Disproof, measured on a **known-HEALTHY** wwwrootsdx socket:

```
stat -c %i  ->    12059
ss  inode   ->  1445811
```

A reclaim gated on that fires on healthy servers and kills them. It
shipped, passed three test arms, and was caught only by adding a
**healthy-box arm** (ARM-0). The three original arms all ran against the
broken state, where an ABSENT path satisfies any mismatch test.

**Lesson: a predicate tested only against the failure cannot be
distinguished from one that is always true.**

The correct gate is the client's own question — `tmux -S $sock
has-session` fails while a server is alive on that path. No inode
arithmetic. A live server no client can reach IS the orphan.

## The observation above that was right, and load-bearing

"Only the /tmp-resident socket was lost; wwwrootsdx's `~/.local/state`
socket survived" is correct and remains the best clue for GOAL-1.

## What shipped

| item | change |
|------|--------|
| 7.2 | `stale_socket_reclaim()` — BROKEN is no longer terminal |
| 7.4 | `lserver-supervise.timer` — boot-hook failure now retries |
| 7.5 | `service-ready.sh` — the gate could not go red; now it can |
| 7.6 | rationale recorded in the script header |
| 7.1 | inotify trap (auditctl impossible here), armed on c03 |
| 7.3 | DEFERRED — would blind 7.1's trap |

## Three traps found while fixing, each a silent wrong answer

1. **`pgrep -x tmux` matches nothing** — the server's comm is
   `tmux: server`. The obvious repair, `pgrep -f tmux`, is *worse*: it
   also matches the wwwrootsdx-mcp server, so a reclaim would have killed
   a healthy unrelated service. The pid is now derived from the socket.

2. **`KillMode=control-group` made the retry timer destructive.** The
   supervisor reported `READY HEALTHY`, systemd then reaped the cgroup and
   killed the tmux server it had just created — leaving a socket file, no
   listener, and `:11434` at 0. The unit exited **0**. The timer
   manufactured the outage it exists to repair, silently. `KillMode=process`
   is load-bearing. The `[boot]` hook never had this bug because it is not
   a unit: porting a working command into systemd changes its process
   lifetime, which a green exit code will not tell you about.

3. **The gate graded that the probe SPOKE, not what it SAID.**
   `service-ready.sh` used `[ -n "$s" ]` on the supervisor's status line —
   and BROKEN has a status line too. It returned `VERDICT=READY`, exit 0,
   on a box with no attachable session. The verdict loop then used a
   *blacklist* (`= "NO"`), so the new BROKEN/ABSENT strings would still
   have graded READY. Both fixed; mutation-tested red and green.

## Still open

The crash trigger. `auditctl` **cannot run on this kernel** (no audit
subsystem; `/proc/sys/kernel/audit_backlog_limit` absent), so plan item
7.1's own command was a dead end. Substituted an inotify watch on c03
(`/var/log/tmux-sock-watch.log`), verified firing on an induced delete.

**Honest limit:** inotify reports the event, not the culprit's pid — the
exact gap audit would have closed. The context snapshot is a proxy. If the
next event does not name a plausible actor, this rung is exhausted and the
next one is a kernel with audit, not a cleverer userspace watch.


---

# THE REAL ROOT CAUSE, found by actually restarting the VM (2026-09-17)

Everything above — including the fix — was verified by **inducing** the
broken state (deleting a socket). That tests the repair, not the crash.
Running the real experiment (`shutdown -h now` inside the distro, then
`/End`+`/Run` on `fleet-wsl-boot`) found two defects no induced test
could reach.

## 1. The socket was probably never deleted. The DIRECTORY is root-owned.

After a genuine boot:

```
$ ls -lad /tmp/tmux-1000
drwxr-xr-x 2 root root /tmp/tmux-1000
$ sudo -u bazhou tmux ls
directory /tmp/tmux-1000 has unsafe permissions
```

tmux refuses a socket directory it does not own. So the supervisor's own
`new-session` cannot produce a reachable session, `wait_for_healthy`
times out, and the box lands in BROKEN with an orphan holding `:11434` —
**the original half-recovery, reproduced from a cold boot.**

This retires the mystery this doc spent its first half chasing. A
root-owned directory at boot explains every observation, including the
asymmetry that looked so damning: wwwrootsdx's socket lives under
`~/.local/state`, a directory root never creates at boot.

Fix: `ensure_socket_dir()` hands `/tmp/tmux-<uid>` back to the service
user at 0700 before any state decision.

## 2. Nothing started wwwrootsdx at boot. Ever.

`:47390` came back **0** after the restart, and no unit, no `[boot]`
hook, and no scheduled task on the box would ever start it. It survived
every previous probe only because the VM had never actually restarted.

lserver had a boot hook; wwwrootsdx had nothing. Fixed with
`wwwrootsdx-mcp.{service,timer}`.

## The lesson

**An induced failure tests the repair, not the crash.** Both defects were
invisible to every test that did not actually restart the machine — and
one of them was the true root cause the whole investigation was after.


## Follow-up 2026-09-17 — a latent bug in the fix itself, and the upstream driver

Writing the upstream write-up surfaced a third defect, this time in **our
own patch**: `ensure_socket_dir()` had

```bash
install -d ... || return 0      # WRONG
```

which bails out of the repair exactly when it is most needed — an
existing root-owned dir is both the case the function exists for and the
case most likely to make `install -d` fail on a stricter system. Not
reachable as root on these boxes (measured: `install -d` chowns an
existing dir, rc=0), so it was latent rather than live. Hardened to
`|| true` + an explicit `[[ -d ]]` guard, redeployed 5/5 HEALTHY.

Also caught while writing the hermetic test for it: **testing with a root
`SERVICE_USER` makes the test pass vacuously** (`root 755 -> root 700`
satisfies an owner assertion that never changed). With
`SERVICE_USER=bazhou` it reads `root 755 -> bazhou 700` and can actually
fail.

Upstream driver doc: `/mnt/c/wam/.github/REPL/fix.archive/lserver-tmux-half-recovery-after-wsl-restart.md`.
Verified both defects are still present in that checkout's `master`
(newer than the clone the fixes were written on — it carries `cdf8250`
and `7f10202`), and that every anchor the suggested patches need still
exists there.


---

# The trap fired — 2026-09-17T02:35:41Z, and it corrects this doc twice

## 1. G5 is proven in production, not in a simulation

Every acceptance until now was a failure I induced or a restart I ran.
This one arrived on its own:

```
02:32:05Z STATE HEALTHY   tmux_pid=1248 listeners=1
02:35:41Z DELETE default                          <- the inotify trap
02:36:02Z STATE BROKEN    sessions=0  listeners=1
02:36:02Z RECLAIM unreachable tmux server: pids=1248,
02:36:06Z RECLAIMED -> CREATED
02:36:09Z READY HEALTHY   tmux_pid=7323
```

**Four seconds, no human.** Same shape as the original fleet incident: a
live server, a vanished path.

## 2. The root-owned-dir mechanism is NOT the whole account

The section above concluded the directory is poisoned *at boot*. This
event happened on a box with **unbroken uptime** — no reboot since
2026-09-16 03:43, no OOM, `/tmp` 1% full, no human action for 85 minutes.

So something also removes the socket path **on a running system**. The
boot mechanism is real and worth fixing; it is not the only one.

Ruled out for this event, measured: reboot, OOM, disk pressure, and the
readiness gates' own `l-server-tmux status` probe (tested directly —
socket inode unchanged, server untouched). Correlated but unexplained:
docker is crash-looping on that box (restart counter **86**, containerd
socket timeouts). Not a mechanism, just a coincidence in time.

## 3. :trap: the watcher was half-broken and its log looked healthy

`inotifywait`'s `%e` is **UPPERCASE** (`DELETE`), and the case pattern
matched `*delete*`. So for this event — the one event it existed to
capture — the trap logged a bare line with **no process table and no
journal**. The event count looked fine; the payload was empty exactly
where it mattered.

**A watcher whose output you never inspect on a real event is not a
watcher.** Fixed to match both cases, enriched with `fuser -v` on the
socket dir and a 90-second process window (the closest userspace gets to
naming a culprit with no audit subsystem), verified firing — an induced
delete now records the responsible process by name — and armed on all
five boxes rather than one.
