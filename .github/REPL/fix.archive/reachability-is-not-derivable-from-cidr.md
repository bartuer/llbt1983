# Reachability is a MEASUREMENT, not a property of the address

MEASURED 2026-09-24 from helix (10.18.2.161) and cj00 (10.12.0.153).

## The question

`bin/fleet-ips.json` schema 2 carries each region's `block` and `gateway`:

| region | block | gateway |
|---|---|---|
| southeastasia | 10.30.0.0/17 | 10.30.0.1 |
| eastasia | 10.18.0.0/17 | 10.18.0.1 |
| japaneast | 10.12.0.0/17 | 10.12.0.1 |

That is enough to make a routing layer look obvious: *same /17 is direct,
different /17 goes via the gateway.* **Both halves of that are false here,
and each was measured false separately.**

## Falsification 1 — same next hop, opposite outcome

```
$ ip route get 10.30.2.154   ->  via 10.18.0.1 dev eth0
$ ip route get 10.12.0.153   ->  via 10.18.0.1 dev eth0
```

Identical next hop. 10.12 answers on :2200 in **47ms**; every one of the
15 southeastasia boxes is dark. The kernel's routing table says these two
destinations are the same kind of thing. The network disagrees.

**Reachability here is POLICY, and a route lookup cannot see policy.**

## Falsification 2 — same /17 is not reachable either

From cj00, *inside* 10.12.0.0/17, only **4 of 12** japaneast peers answer.
A CIDR rule saying "intra-region is free" is wrong on **8 of 12** edges.

## The theory this refutes

The working theory was **cross-project policy**: boxes in different Dev Box
projects cannot dial each other, so a peer inside the region would see more
than helix does.

It does not. Two observers, 28 boxes, **28/28 identical verdicts**:

```
BOX    CPC-bazho-DOABL  cj00  VERDICT
cj06   open             open  up
cj08   dark             dark  dark
c01    dark             dark  dark
```

cj00 sees *exactly* the set helix sees — cj00, cj06, cj07, cj10. The
boundary is not between observers, so it is not about who is asking. The
most likely remaining explanation is simply that the other eight boxes are
not running (ARM could not be queried -- see the correction below), which
is a far duller answer than a policy mesh and fits the data better.

:trap: **THE AGREEMENT IS ONLY EVIDENCE IF THE OBSERVERS ARE INDEPENDENT.**
A remote probe that silently falls back to running locally produces perfect
agreement *by construction* — the same failure class as `-t win` answering
from Linux. The latency matrix is the proof it did not:

| observer | ->cj06 | ->cj00 | ->helix |
|---|---|---|---|
| helix | 47ms | 47ms | **1ms** |
| cj00 | **3ms** | **0ms** | 48ms |

The numbers invert. A local fallback would have printed helix's row twice.

## Confirmed with a THIRD observer (2026-09-24, later)

cj06 was pulled to `aee2f6e`, ran `fleet-connect.py` unmodified, and its
view was merged back. **Three observers x 28 boxes = 84 verdicts, 84
unanimous, zero SPLIT.**

Independence re-checked — each observer sees itself fastest, and helix
sits ~47-49ms from both japaneast boxes:

| observer | ->cj00 | ->cj06 | ->cj10 | ->helix |
|---|---|---|---|---|
| helix | 47ms | 47ms | 48ms | **0ms** |
| cj06 | 13ms | **1ms** | 9ms | 47ms |
| cj00 | **0ms** | 4ms | 13ms | 49ms |

Three distinct fingerprints, so these are three real vantage points and
not one probe reported three times.

**This makes the cross-project theory much harder to hold.** Under a
policy mesh, three observers in two regions would be expected to disagree
*somewhere*; they agree everywhere. The reachable set is the same four
boxes no matter who asks, which points at the boxes themselves rather than
at the paths between them.

Still NOT proven: that the other 24 are powered off. ARM could not be
queried -- `fleet.py ls` HANGS (exit 124 at a 120s timeout), and the ARM
token is NOT the cause: `fleet.py token` succeeds and the cached token is
valid. **I attributed this to the token before measuring it, and that was
wrong** -- a silent `rc=0` from a backgrounded run looked like an empty
result, when it was a truncated one. The hang is unattributed. The claim
here is only
the negative one: **whatever makes them dark is not observer-dependent.**

## What was built

- **`bin/fleet-connect.py`** — measures the graph, writes
  `bin/fleet-connection.json`. Multi-observer (`FLEET_OBSERVERS=cj00`).
- **`bin/fleet-connection.json`** — schema 1. Stores *observations*
  (observer, timestamp, method, per-edge state+latency), never conclusions.
- **`bin/fleet-connect.py merge a.json b.json`** — folds a peer's graph
  in, newest `at` wins so the result cannot depend on argument order.
- **`bin/box-pull.sh`** — pulls on a box and grades on the COMMIT MOVE.
- **`bin/fleet-route.sh`** — `reachable` / `dark` / `broadcast` / `table` /
  `observers`, for `fleet_ssh` to build a scope from measured edges.

Identity stays in `fleet-ips.json`; reachability lives in
`fleet-connection.json`. They are different kinds of fact with different
shelf lives — an IP is stable, an edge is true only at the moment it was
dialled, which is why every observer carries its own `at` and
`fleet-route.sh` warns past one hour.

## :trap: A dark edge is not a dead box

A silent drop is indistinguishable from a closed port by timing alone:

| dial | result |
|---|---|
| cj00:2200 | open, **54ms** |
| cj00:9999 (host provably up) | drop, **6005ms** |
| c01:2200 | drop, **6009ms** |

I nearly recorded "fast refuse = reachable host, slow timeout = unroutable"
as a diagnostic. The middle row kills it: a closed port on a **reachable**
box times out exactly like an unreachable one — nothing sends RST. So
`state` is only `open` or `dark`, and `dark` is defined as *no answer
observed from this observer*, never *down*. Attributing a cause requires a
second observer, which is why the file is observer-keyed at the top level.
