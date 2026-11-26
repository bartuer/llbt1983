# Is a cluster necessary here? — the orchestration shape of this fleet

Companion to `k3s.md`, which is the raw 2026-09-07 transcript of the
"can 30 dev boxes be a k8s cluster?" conversation.  That file is the
*input*; this one is the *decision*, restated after four more days of
measurement.  Written 2026-09-09 because the question keeps coming back
in slightly different clothes — and each new framing deserves a real
answer rather than a pointer to a ruling.

## The question is really three questions

Each was asked separately, and they have different answers:

| # | Question | Shape | Needs a scheduler? |
|---|---|---|---|
| 1 | "send the same command to all 31 boxes" | scatter-gather | **no** |
| 2 | "one MCP listener per box, send arbitrary queries" | stateful worker pool | **no** |
| 3 | "boxes report capacity, tasks get allocated" | pull-based work queue | **a gate, not a scheduler** |

Only #3 involves a placement decision at all.  #1 and #2 are *addressing*
— every box gets the same thing, or a named box gets a specific thing.
Nothing chooses **where** work runs, and choosing where is the entire job
of an orchestrator.

## Why #3 still does not need k8s

This is the interesting case, so it gets the real argument rather than a
citation.

**The allocation is one-dimensional.** Every task is an Excel leg; every
box has the same measured ceiling (~6).  Placement collapses to
*"any box with `active < pool`"* — an integer comparison.  Kubernetes'
scheduler exists for multi-dimensional fitting: cpu × memory × affinity ×
taints × topology spread.  Here there is one dimension and one resource
type, so the optimiser has nothing to optimise.

**Overshoot is catastrophic, not degrading.**  Measured (7.2,
`omni-parallel-ceiling.md`):

```
 6 legs   OK
 8 legs   flaky
12 legs   0/12 returned   "hard cliff — total sideload collapse"
```

and exceeding one box's budget loses **that box's whole batch**, not just
the excess leg.  A k8s scheduler is built on the opposite assumption: it
over-commits deliberately, expecting throttling, eviction and
rescheduling to absorb the error.  Applied here, its normal behaviour is
our worst failure.  What this workload wants is a **hard admission gate**
(`active < pool`, refuse otherwise), which is 15 lines, not a control
plane.

**The allocator already exists.**  `excel-pool-server.mjs` bounds
concurrency in one place and reports `/health {pool, active, queued}`.
Adding k8s would stack a second scheduler on a working one, and the two
would disagree about capacity — the first one to be wrong wins.

**The scarce resource is not what a cluster manages.**  RAM would allow
~81–245 legs per box; the real ceiling is ~6, set by a *host-global
sideload race on Office state*.  A bin-packer optimises CPU and memory —
precisely the axes that are not binding.

## And the network makes it worse than merely unnecessary

This is the fact that changed since `k3s.md` was written, and it inverts
the usual trade-off.  Measured this session:

```
helix (eastasia) → C02 (southeastasia)   REACHED in 4.0 s
cross-region inbound TCP, any port        TimeoutError
```

ssh reaches C02 with **zero inbound ports open**, via
`ProxyCommand → C02win → sv` — a relay each box dialled *outbound*.
Every port k3s needs is **inbound**: 6443 (API), 10250 (kubelet),
UDP 8472 (VXLAN).  `k3s.md` itself flags this: *"check that the LAN
allows UDP 8472 or switch to wireguard backend."*

So on this estate a cluster is not a heavier alternative that buys more
capability.  It **cannot form at all** without the ~15-box consolidation
rebuild that item 2.2 explicitly rules *DO NOT SPEND*.  It is a costlier
option that buys strictly less.

## What we build instead, and its real name

Two levels, and the split matters:

```
fleet  →  allocates a BATCH to a box     (one multiplexed ssh connection)
box    →  allocates LEGS to Excel        (local HTTP to /capture)
```

The upper level is **scatter-gather with backpressure**; the lower is a
**bounded worker pool**.  Neither is novel — this is the `pdsh`/Ansible
fan-out shape with a persistent agent, or "MapReduce without the reduce".

**Do not allocate individual legs from the fleet.**  It multiplies
connections by 6 for no gain and walks into `sshd MaxStartups`.  And
dispatch is not the bottleneck anyway: multiplexed ssh costs 20 ms
against a leg that runs 10–20 s — **~0.2%**.  Driving dispatch to 1 ms
would save ~0.19%, which is real and irrelevant beside a ceiling of 6.

## When this ruling should be revisited

The ceiling is recorded in the plan, and it is a condition, not a "never":

```
# kiss: ssh fan-out + the existing pool server; upgrade to a real
# scheduler only when a SINGLE box must host >1 concurrent Excel leg
# AND the pool server can no longer arbitrate them — i.e. when the
# constraint stops being a per-box singleton and becomes genuine
# multi-tenant bin packing.
```

Three concrete triggers, any one of which reopens it:

1. **Workloads stop being uniform.** If legs start differing in memory or
   runtime by more than ~2x, placement becomes multi-dimensional and an
   integer gate is no longer sufficient.
2. **The ~6 ceiling stops being host-global.** If Office state gets
   properly isolated (containers, separate sessions), the constraint
   becomes real bin packing.
3. **Inbound ports open across regions.** If the network is ever
   consolidated for other reasons, the "cannot form" argument evaporates
   and only the "unnecessary" one remains.

None of these is close today.

## The meta-lesson

`k3s.md` was 189 lines of transcript; the plan's ruling was once 135
lines of rebuttal, cut deliberately to ~20.  **The length was itself the
signal** — a settled question being re-argued every time it was touched.

The fix is not to refuse the question.  It is to answer the *specific
framing* asked, since each one ("MCP listener?", "capacity reporting?")
is a genuinely different design, and only then point at the ruling.  A
question that gets a citation instead of an answer will be asked again.


## Fourth framing, 2026-09-11: "each box reports its IP/Port/services"

User asked: *"do we need setup minimal k3s like orchestrator, let's each
box report it's IP/Port, services"*. This is a **fourth** question, and
per this file's own rule it gets an answer rather than a citation.

It is **not** question #3 (capacity → allocation). Nothing here chooses
*where* work runs. It is a **service-discovery / registry** question:
what exists, where, and is it up. That is real, and it is currently
missing — `fleet ls` printed `0 IPs known` on a healthy fleet.

### The registration channel already exists, and it is the tunnel

Every provisioned box already dials **outbound** to sv with the shared
`relay2.key`, supervised by a `fleet-tunnel` scheduled task. Measured:

```
C01win  %ProgramData%\ssh\fleet -> relay.key, relay2.key
        fleet-tunnel             -> Running
sv:2301 -> SSH-2.0-OpenSSH_for_Windows_9.5   (C01)
sv:2302 -> SSH-2.0-OpenSSH_for_Windows_9.5   (C02)
sv:2323 -> SSH-2.0-OpenSSH_for_Windows_9.5   (helix)
```

**A box that holds its tunnel open has registered; one that does not, has
not.** That is exactly what an agent's heartbeat would tell us — except
it is already running, already supervised, already survives reboot, and
needs no new port, no new daemon and no new credential.

So the registry is not a thing to build; it is a thing to **query**. The
fix that closed the user's actual complaint was ~40 lines in `fleet ls`:
probe the boxes that have an ssh alias, concurrently, and cache what
comes back. `helix 10.18.2.161`, `C01 10.30.2.154`, `C02 10.30.2.95` —
learned live from an empty cache.

### Why an agent would be worse here, not merely bigger

- **It duplicates a supervised channel.** The tunnel is already the
  liveness signal. A second heartbeat can disagree with it, and then the
  fleet has two answers to "is this box up" and no tiebreak.
- **It needs the thing we do not have.** An agent that *reports in* wants
  an inbound endpoint or a broker. Re-measured today: `C01 → helix:22`
  is still **BLOCKED**. Cross-region inbound remains shut, which is the
  same fact that stops k3s forming.
- **Services are per-box singletons, not a fleet pool.** `/health` on
  `excel-pool-server` already reports `{pool, active, queued}` for the
  one resource that is actually scarce. A fleet-level service registry
  would aggregate numbers whose only consumer is the box itself.

### The k3s triggers, re-tested today

Trigger 3 ("inbound ports open across regions") is the one this framing
would need, and it still fails:

```
C01 -> helix:22   BLOCKED   (cross-region inbound still shut)
```

k3s needs 6443, 10250 and UDP 8472 **inbound**. We cannot get TCP/22.
The ruling stands: on this estate a cluster is not a heavier alternative
that buys more — it **cannot form**.

### What the answer is instead

```
registration  = the box dials sv (already built, already supervised)
discovery     = ask the tunnels / ask the boxes  (fleet ls, now live)
capacity      = excel-pool-server /health        (already exists)
```

Three layers, all present, none of them a control plane. The genuine gap
the question exposed was **`fleet ls` not probing** — now fixed — and
**28 boxes never provisioned**, which is 3.8's work and, measured today,
is *not* blocked by 3.10.

### The five orchestration shapes — one recipe each (59 J.1)

Classic orchestrator patterns, mapped to the tool that already does each
one. Pick the shape first. The room is needed only when the work must
outlive a pane.

| shape        | recipe (runnable as written)                                          | state kept    |
|--------------|-----------------------------------------------------------------------|---------------|
| fan-out read | `.github/skills/fleet_ssh/fleet-ssh.sh -b all -j 16 up=uptime`        | none (stdout) |
| broadcast    | `cli <group\|box> "<msg>"`  (dry: `cli --list` shows the targets)     | none          |
| ask+collect  | `cli ask s:<name> "<q>"` (sends, waits for that turn's end, posts the reply as a `finding`) | room finding  |
| distribute   | `room post task "<t>" --ref P --repo R --needs N --done-when W` / `room next` | room thread |
| helper pairs | `bin/fleet-route.sh table`, then ROOT + 1 box-pinned child per fix-group + integrate `--deps` | room thread |

- **fan-out read** is reading only (fleet_ssh "When NOT to use it").
  Anything that writes is a script you fan out.
- **broadcast** types into panes and leaves no record. Use it to wake
  sessions, never to hand them work.
- **ask+collect**: a bare `cli` send plus capture-pane loses the answer when
  the pane scrolls. `cli ask` (J.2) reads the reply from the target's
  events.jsonl and posts it as one `finding` to the target's first room.
  Only ask a session that is idle or that you own: the text goes straight
  into its input box. Measured 2026-10-01: a question sent to a session
  with a human typing landed inside the human's draft.
- **distribute** goes to whoever acks first. One task for N problems means
  one claimant does all N (fix.archive/room-task-distribution-harness.md),
  so split by fix group. The claimant joins the room on claim (J.4).
- **helper pairs** is distribute with `needs.box` pinned to the nearest
  green box that can reach the group (room SKILL "Community help").
