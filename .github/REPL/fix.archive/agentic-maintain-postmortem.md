# Postmortem: the `repair` and `reboot` rooms as an agentic control plane

Date: 2026-10-01. Scope: plan 57 (service discover), 58 (service repair),
50/52/54 (session survive / recover / boot heal), all carried over plan 36
rooms. Author: cj07 `36-agent-room-u2`. Every number below was measured on
2026-10-01 between 03:30Z and 04:40Z. None of them is an estimate.

## 1. What we built, in Kubernetes terms

The fleet is 31 boxes: WSL hosts and containers, with no k8s anywhere.
Over plans 50–58 it nevertheless grew the same four loops that a k8s
control plane runs. The difference is that the controller is an LLM
session working in a room, not a Go reconciler.

| k8s primitive               | Ours                                                           | Where                                   |
|-----------------------------|----------------------------------------------------------------|-----------------------------------------|
| Desired state (spec)        | expected RELEASE per server in `archive/` (sha), `cli` manifest | `recipes.sh svc` EXP, `cli-restore.py` |
| Liveness/readiness probe    | `bin/svc-probe.sh`, piped over ssh; graded ok/old/DOWN/OFF/`?` | `.github/skills/fleet_ssh/recipes.sh svc` |
| Service discovery           | `svc` sweep over `fleet.tsv`; `cli -r` for sessions            | plan 57                                 |
| Reconcile (Deployment ctl)  | `bin/service-provision.sh`, which is version-aware and skips steps already at sha | plan 58 B.1                             |
| restartPolicy: Always       | systemd units + `.timer`s (wwwrootsdx-mcp, lserver-supervise, alserver, container-up) | `bin/*.service`                         |
| Pod restart after node boot | `cli-restore-save.timer` (1/min manifest) + `cli-restore.service` + HEAL | plans 50/52/54                          |
| Controller manager          | `bin/room-dispatch.py --all --watch` per island hub (systemd)  | plan 36 v2 B.2/C.2                      |
| Work queue / Events         | room channel `/var/lib/agent-room/<chan>.jsonl` on the hub      | `bin/room.py`                           |
| Node affinity               | `--needs '{"box":"c07"}'` pin (58 A.1), `tier`, `island`       | `room.py` ~L743                         |
| Lease / leader reclaim      | `room recover` reopens tasks whose claimant is dead            | plan 54                                 |
| kubectl / API               | `cli`, `room`, `cserver` MCP (`community_*` tools)             | `bin/cli-sessions.sh`, `bin/cserver.py` |

The agentic part is the operator. It is a copilot session that reads a
task and does whatever the problem needs: provision, ssh, WinRM, read
events.jsonl. A fixed playbook does not limit it. On c07 that is how it
found an unlisted root cause, an E2E script that ran `wsl --shutdown`
(see §3).

## 2. Measured state (04:25–04:40Z)

- Rooms: `repair` had 11 progress, 6 join, 9 finding, 2 task, 2 ack, 1 done.
  `reboot` had 19 progress, 5 join, 4 finding, 2 issue, 1 task, 1 done,
  1 leave.
- Who posted tasks: **every one of the 3 tasks was posted by hand**, by a
  human or by a session such as c10-al-build or cj00_opus55_commit. No
  process turns probe output into tasks.
- `recipes.sh svc --tsv` at 04:38Z gave 12 problem lines:
  - c07 aserver DOWN (plan 56 / human).
  - c14, c15 and c16 alserver `old:af714d7` against 231a635. This is real
    drift, and no task exists for it.
  - 8 aserver OFF (expected).

  So the sweep sees drift that nobody acts on.
- Dispatchers: three island hubs (cj00wsl, c00wsl, c16wsl) each run
  `room-dispatch.service` with `--all --watch`. That process forks one
  child per active channel; cj00wsl had `repair` and `reboot` children
  up for about 1h. The service is supervised by systemd. **Any one hub
  is a SPOF for its island's wakes**: if cj00wsl is down, main-island
  tasks stay queued and nobody is woken.
- Installed copies vs git: after the 54 wave only c07 and helix had the
  new `/usr/local/sbin/cli-restore.py`. 29 of 31 boxes still ran the
  pre-54 copy, because nothing re-installs when git moves.

## 3. Timeline: the c07 incident (one event, two investigations)

| time (Z) | event |
|----------|-------|
| 04:04:59 | c05 session doing 54 D (task 67f392) runs `test/50.reboot.survive.sh c07` with `T50_STALE_BINDING=1`. That runs `wsl --shutdown` on c07. This is planned, but only room `reboot` knows. |
| 04:05:27 | c07 Linux boot ends. No OOM and no panic (journal). Windows did not reboot (LastBoot 09-24). |
| 04:07    | A `svc` sweep shows c07 `?` ×6. Someone posts repair task 985ef3 (58/E) in room `repair`. |
| 04:10:02 | vmmemWSL starts and boot heal runs, without any human. |
| 04:13    | All six c07 services are back (`svc -b c07`: 5 ok, aserver DOWN belongs to plan 56). |
| 04:14–19 | cj07 (room `repair`) and a c07 54 session (room `reboot`) **each** find the cause via WinRM / journal. They reach the same conclusion separately. |
| 04:19:45 | 985ef3 is posted done (ref 5168d7f), but there was nothing to repair. |

The self-heal worked. What failed was coordination: a planned disruption
in one room caused a false alarm in another room, and two sessions
spent about 10 minutes each finding the same cause.

## 4. What worked

1. **Boot heal is hands-free.** c07 went from WSL shutdown to all
   services ok in about 8 minutes with no session involved. Pieces:
   cli-restore + HEAL + lserver self-reclaim + timers.
2. **Probe compares to a release, not to other boxes.** "old" means "not
   the archived sha", so c14/15/16 alserver drift is unambiguous.
3. **Box pins** (`--needs box`) send a repair to the box that has the
   problem, and the dispatcher wakes a joined session there.
4. **Agentic diagnosis** went outside every playbook: WinRM from a peer,
   then events.jsonl on c05, then `wsl --shutdown` as the cause. No
   scripted controller would have found that.
5. **Dispatch is event-driven (inotify)**, not polled. Wakes cost nothing
   while idle.

## 5. What did not work (gaps → plan 59)

| # | Gap | Evidence | k8s analogue we lack |
|---|-----|----------|----------------------|
| G1 | **Open loop.** Probe output never becomes a task without a human. | 3/3 tasks were hand-posted; c14/15/16 alserver drift had no task at 04:38Z. | controller watch → reconcile |
| G2 | **No maintenance window.** A planned reboot raised a repair alarm. | c07 04:04:59 → task 985ef3. | `kubectl drain` / cordon, Alertmanager silence |
| G3 | **No cross-room dedup.** One incident was investigated twice. | 58/E in `repair` and 54/H in `reboot`. | one object, one owner (ownerRef) |
| G4 | **Installed-copy drift.** git moves, `/usr/local/sbin/*` does not. | 29/31 pre-54 `cli-restore.py`. | image tag → rollout |
| G5 | **Unsafe pull.** `box-pull.sh` `git pull --autostash` left conflict markers in a live script and broke `cli`. | cj07 (b1ed23d) and c09 `bin/cli-sessions.sh`. Found only via a nameless `cli -V all` row. | atomic image swap |
| G6 | **Container restart=no.** | c07 officeagent-dev. | restartPolicy |
| G7 | **Hub SPOF per island.** | One `room-dispatch.service` per island. No standby. | HA control plane / leader election |
| G8 | **Close is manual.** A task is "done" when a session says so, not when the probe agrees. | 985ef3 closed by a session post. | status from observed state |

## 6. Lessons

- The *agent* is the right tool for the unknown cause. It is the wrong
  tool for noticing that something is wrong. Noticing should be a
  cheap deterministic sweep that posts tasks. Diagnosis and repair
  should be left to agents.
- A planned disruption must be announced on the same channel the
  alarms read. Otherwise the fleet investigates its own tests.
- A tool is not rolled out when it is in git. It is rolled out when
  the installed copy on every box reports the git version.
- "Done" should be decided by the probe, not by the session.

Follow-up: `.github/REPL/59.agentic.orchestrator.cserver.org.txt`.
