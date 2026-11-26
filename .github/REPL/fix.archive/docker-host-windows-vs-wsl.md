# Docker host: Windows tier or WSL tier? — a survey, and the conclusion

Deliverable of plan `08.docker.host.survey.org.txt`. Measured 2026-09-16
across the five reachable boxes, both tiers. Every number below is a
command and its output (R-MEASURE); nothing here is an estimate, and this
survey changed no box state.

Audience: whoever owns the Dev Box pool image.

## The question, and why it turned out to be the wrong one

The plan asked: should the container runtime live on the **Windows** tier
(Docker Desktop) or inside the **WSL** distro (Docker CE)? — and asked for
the measured cost of the drawback the user named:

> docker in WSL: on WSL shutdown/reboot the engine and containerd stop,
> running containers vanish, and NOTHING on the Windows Desktop side shows
> that it happened.

The survey answers it, but the decisive finding is that **the two options
are not interchangeable**. The comparison presumes Desktop and CE are two
hosts for the same Linux workload. On this fleet they are not.

## Evidence

`mNN` (mesh, 10.30 subnet) and `cNN` (relay, via `sv`) are the same five
boxes at two tiers: `m01`=`c01` … `m05`=`c05`.

| box | WHERE (WSL tier) | AUTOSTART | WIN_CLUE (Windows tier) |
|---|---|---|---|
| c01 | Docker CE 29.8.0, `docker0` present | enabled + active, socket-activated | Desktop 4.51.0, svc Running, GUI 0 |
| c02 | **ABSENT** (no docker binary) | not-found / inactive | Desktop 4.51.0, svc Running, GUI 0 |
| c03 | **ABSENT** | not-found / inactive | Desktop 4.51.0, svc Running, GUI 0 |
| c04 | **ABSENT** | not-found / inactive | Desktop 4.51.0, svc Running, GUI 0 |
| c05 | **ABSENT** | not-found / inactive | Desktop 4.51.0, svc Running, GUI 0 |

### The finding that reframes the question

The Windows engine is **not a Linux-container host**:

```
OSType          windows
Isolation       hyperv
ServerVersion   20.10.13
OperatingSystem Windows 10 Enterprise Version 2009 (OS Build 26200.9445)
c05             NO_ENGINE   (service Running, engine not answering)
```

Docker Desktop here is in **Windows-containers mode**. It cannot run the
fleet's Linux images at all — `officeagent-dev`, the `api-server`
container, the arcadia base, every image this repo builds. The "Windows
tier" column is therefore not a slower or costlier way to run the
workload; it is **not a way to run the workload**.

Note also the engine version gap: Desktop's daemon is **20.10.13** against
CE's **29.8.0** on c01 — a very old daemon, independent of the OSType
problem.

### The named drawback, measured

Three of its four mechanisms do **not** apply to this fleet as written:

| mechanism (from `k3s.md`, C2) | measured state | verdict |
|---|---|---|
| "no systemd by default, so a service won't auto-start" | `/run/systemd/system` present **5/5**; `/etc/wsl.conf` has `systemd=true` **5/5** | **already remediated** |
| "engine won't come back" | c01 `docker.service` `enabled`, `NRestarts=0`, triggered by `docker.socket` | **auto-starts** |
| "running containers vanish" | `docker ps -a` = **0 on all five boxes** | **nothing to lose today** |
| "nothing on the Windows side shows it" | Desktop svc `Running` on 5/5 regardless of WSL engine state | **CONFIRMED — see below** |

Only the fourth survives, and it survives in a worse form than stated.

### "No clue on the Windows Desktop side" — confirmed, and inverted

The claim was that the Windows side shows nothing when the WSL engine
dies. What is measured is stronger: the Windows side shows a **positive
but misleading** signal.

`com.docker.service` reports `Running` on **all five** boxes — including
the four with no Linux docker binary at all, and including c05 whose own
Windows engine answers `NO_ENGINE`. An operator reading the Windows
service state concludes "docker is healthy" on a box that cannot run a
Linux container and has no engine at all.

That is not an absent signal; it is a **false-green**, which is worse. It
is the exact failure shape `copilot-instructions.md` exists to prevent.

### The 11-minute gap that was not a fault

c01 booted `10:23:14` and its engine started `10:34:57`. That reads like a
delayed or failed autostart. It is neither: `docker.service` is
`TriggeredBy: docker.socket`, so the engine is **lazily socket-activated**
and starts on first use, not at boot. Install predates boot by two days
(`2026-09-14 17:37`) and `NRestarts=0`.

Recorded because the naive reading — "autostart is broken" — is the one
this survey was most likely to produce.

## Conclusion and recommendation

**Run the container runtime in the WSL distro (Docker CE). Do not move it
to the Windows tier.** On the measured evidence this is not a close call,
and it is not primarily about performance or licensing:

1. **Desktop cannot run the workload.** `OSType=windows`,
   `Isolation=hyperv`. Every Linux image this fleet uses is unrunnable
   there. This alone decides it.
2. **The WSL drawback is mostly already paid off.** systemd is enabled
   fleet-wide, the engine is enabled and socket-activated, and there are
   zero containers to lose.
3. **Desktop carries a licence cost while dormant** — 4.51.0 installed and
   its service Running on 5/5, with GUI process count 0 everywhere. It is
   billable and idle. See
   [`docker-desktop-licence-exposure.md`](docker-desktop-licence-exposure.md)
   (C1): image-baked on a minority of boxes, upper bound 14 of 31.

### The real problem this survey found

The framing question is not where the runtime should live. It is that
**4 of 5 boxes have no Linux container runtime at all**. The service and
harness stages (plans 06/07) assume one. Plan 07's own context already
records `docker ps` returning nothing fleet-wide and calls the middle link
down; this survey supplies the cause — the engine is not merely stopped on
c02–c05, it is **not installed**.

Two things follow, and both belong to other plans (this is a survey; it
deliberately does not remediate):

- **Install Docker CE on c02–c05** and put it in the provisioning script,
  not just on the boxes — R-REPEATABLE's two halves. `bin/container-up.sh`
  is the natural owner.
- **Do not trust `com.docker.service` as a health signal.** Any readiness
  probe must ask the tier that will actually run the container
  (`bin/service-ready.sh` / `harness-ready.sh`), because the Windows
  service says `Running` on boxes with no Linux engine.

### Remediation this survey deliberately does NOT execute

Per the plan's `:SURVEY_NOT_A_FIX:` ruling: the systemd + Windows
scheduled-task path (A-remediate) and the k3s / Hyper-V VM path
(C-migrate, [`k3s.md`](k3s.md)) are both out of scope here. Given finding
2, A-remediate is largely moot — systemd is already on. The live gap is
installation coverage, not lifecycle.

## Caveats on scope

- **Five boxes, not 31.** `~/.ssh/config` carries five stems; the fleet is
  31 (`inventory.tsv`). Per R-FLEET this is a per-box table and must not
  be read as a fleet verdict. c01 is the driver's own box.
- **A config gap is not a measurement.** The first Windows sweep returned
  `(unreachable)` on 5/5 because no `cNNwin` blocks existed — not because
  Desktop was missing. Reading that as "no Windows signal" would have
  inverted the conclusion.

  The repair is **`python3 bin/fleet.py sshconfig`**, not hand-editing.
  The live `~/.ssh/config` had drifted to mesh-only (`sv` + `m01..m05wsl`,
  generated by `fleet-mesh-keys.sh`), dropping the Windows tier entirely.
  The generator already emits all 16 `cNNwin` blocks with the correct
  relay ports — verified independently here by `ssh-keyscan`: c01→2301 …
  c05→2305, all five answering `OpenSSH_for_Windows_9.5`, matching the
  generator's map exactly. This is the repo's own standing rule
  (R-ALIAS: *"regenerate rather than read"*) hit from a new direction — a
  stale config loses a whole TIER, and the loss presents as a fleet-wide
  `(unreachable)` that reads like a dead estate.
- **No reboot was performed.** The plan's `:interrupt:` asked whether to
  reboot for a ground-truth "containers vanished" row. Measurement closed
  it instead: with `docker ps -a` = 0 everywhere, a reboot would perturb a
  box in use and demonstrate an empty set.
