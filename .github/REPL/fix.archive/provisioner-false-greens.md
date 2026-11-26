# Four false greens in the stage-2 provisioner

MEASURED 2026-09-18 while executing `13.service.provision.org.txt`
Phases 1–2. Every item here presented as *working* and was not. They
are grouped because they share one shape:

> **The thing that reports success is not the thing you care about.**

Tools: `bin/service-provision.sh`, `bin/fleet-token-install.sh`.
Boxes: c01–c03 (destructive), c04/c05 (read-only controls).

---

## 1. `active` + `enabled` on 5/5, provisioned by nobody

The headline gap. `lserver-supervise.{service,timer}`,
`wwwrootsdx-mcp.{service,timer}` and `tmux-sock-watch.service` were
`active` AND `enabled` on 5/5 — a perfect defence table — while

```
grep -c lserver-supervise bin/service-provision.sh   ->  0
```

Every unit had been placed **by hand**. A sixth box provisioned that
day would have received the three services and none of the retry/boot
machinery: green on `service`, defenceless on `defend`.

**Why the fleet table cannot detect this.** It measures the boxes that
exist. Hand-fixing every existing box makes the table permanently
green, so the table's greenness is *evidence the drift is invisible*,
not evidence it is absent. The only probe that sees it is a `grep` of
the provisioner — or provisioning a fresh box, which nobody does daily.

**The generalisation**: for any fact, ask both questions.
*Is it true on the fleet?* and *is it true in the script?* R-REPEATABLE
calls a fix with only one half "shipping none"; this is what that looks
like when the half you shipped is the fleet.

---

## 2. `is-enabled` is NOT uniformly `enabled`, and demanding it is wrong

The obvious hardening — assert `enabled` on every unit — fails forever
on a correctly provisioned box. Of the five units, only three are
guards; the other two are payloads the guards fire:

| unit | correct state | why |
|---|---|---|
| `lserver-supervise.timer` | `enabled` | guard |
| `wwwrootsdx-mcp.timer` | `enabled` | guard |
| `tmux-sock-watch.service` | `enabled` | guard |
| `lserver-supervise.service` | **`static`** | no `[Install]`; `enable` fails outright |
| `wwwrootsdx-mcp.service` | **`disabled`** | its timer's `OnBootSec=90s` already owns boot; enabling it adds a second starter racing the first for the same tmux socket |

A blanket check here is worse than no check: it reds a healthy box, and
a check that cries wolf gets deleted. **Assert per-unit.**

This does not soften the standing trap — `is-active` is not
`is-enabled`, and a guard that is active but not enabled is armed only
until the next reboot. Both halves still matter *for the guards*.

---

## 3. The provisioner was knocking over the service it then graded

`chown -R bazhou:bazhou /workspace/lserver` in step 4. Both trees were
**already 100% `bazhou`-owned**, so it was believed to be a no-op. It
is not: `chown -R` issues a syscall per file regardless, ~4.5k inodes.

Sampling `:11434` once a second on c01:

```
idle, no provisioner            70/70 UP
full provisioner running         6/70 DOWN   (4–6s outage)
that one chown line, alone       4/45 DOWN   <- isolated
c02, identical run               0/70 DOWN   <- CONTROL
```

Step 4 checks the port 8 s later, so the script reported `p11434=0`
for an **outage it had itself caused** — a self-inflicted red
indistinguishable from a genuinely broken service. This session
dismissed it as transient once before measuring it.

Fix: `find … \( ! -user bazhou -o ! -group bazhou \) -exec chown … +`.
Already-correct tree ⇒ zero syscalls ⇒ no outage. c01 went to
**60/60 UP** across a full run and the run's exit code went 1 → 0.

**The controls are the whole story.** Idle-c01 excluded "the box is
flaky"; c02-under-load excluded "the fleet is flaky" and "my probe is
wrong". Without them a single red sample is unreadable, which is
exactly why it had been waved away.

---

## 4. A refusal that happens after the clobber is not a refusal

`fleet-token-install.sh` untarred **straight into `/opt/fleet-token`**.
Any version check added to it would have run *after* the live server
was already overwritten — the downgrade it exists to prevent has
already happened by the time it can object.

Worse, `service-provision.sh` step 6 did the same thing independently:

```bash
tar xzf /tmp/tserver.tar.gz -C /opt/fleet-token && \
  bash /opt/fleet-token/bin/fleet-token-install.sh
```

The bundle overwrote the server *before* invoking the installer meant
to guard it — so the gate would have been **dead code on the only path
that runs it in anger**.

Fix, both sides: **stage → gate → promote.** Unpack to
`$ROOT.incoming.$$`, order the commits, and only then copy into place.
The provisioner now hands the installer the *bundle* rather than
pre-extracting it.

### 4b. Failing closed fired on every real box, and it was right

The gate orders `RELEASE.json`'s committed SHA with
`git merge-base --is-ancestor`, and fails **closed** when neither
commit can be ordered. On a real box that is the *normal* case: we
commit on the driver, then provision, so the box's clone is behind and
knows neither commit.

```
c03  installed c66615c  incoming 3091b7c  box clone at 8b3d90d  -> UNDECIDABLE -> refuse
```

The wrong fix is to weaken the gate. The **driver's** repo has the full
history, so it proves descent locally and passes the override only when
proven; the box keeps its fail-closed default for hand runs.

**mtime is not a version.** It records when a file was *written*, not
which code it is — a fresh checkout of ancient code has a new mtime,
and this bundle deliberately preserves old ones (`cp -p`). Order the
committed SHA, which cannot be forged by touching a file.

**Grade the mint, not the port.** The upgraded c03 returned
`token_len=2515` against c04's 2511. A bound socket that cannot answer
is the false green this repo keeps paying for.

---

## 5. Bonus: `KillMode=process` silently accumulates watchers

`KillMode=process` is load-bearing on these units — without it, systemd
reaps the tmux server the oneshot just created. But it also means
`systemctl stop` kills **only** the ExecStart bash: the `inotifywait`
it pipes into is orphaned and keeps running.

```
c03  3 live inotifywait   (two from restarts the previous day)
c01/c02/c04/c05  1 each   <- CONTROL
```

All of them append to the same log, so the 7.1 trap's evidence gets
**duplicated** and one delete reads as several. Provisioning reaps by
name before restarting.

Two traps in *detecting* it, both producing a clean `0`:

- **The cgroup does not discriminate.** An orphan reparents to PID 1
  but **stays in the cgroup it was forked into**. On c02 the cgroup
  test scored `strays=0` while `systemd-cgls` listed both watchers
  under the unit. **`PPid` is the fact that changes.**
- **Do not count watchers in total.** `pgrep -c` immediately after
  `systemctl start` races — `inotifywait` is the unit's *grandchild*
  via the pipeline — and a healthy c03 read `0`. R-AWAIT forbids
  sleeping that off, and there is no need to: a **stray already exists
  by definition**, so counting strays cannot race a start.
